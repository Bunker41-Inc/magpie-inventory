# Architecture

> Status: living document. Last reviewed 2026-11-11 (end of initial build).

## 1. Shape of the system

One Rails 8.1 application, one primary PostgreSQL database, one deployable
container image. Everything else (Solid Queue, Solid Cache, Solid Cable) runs on
PostgreSQL as well, so production needs exactly two moving parts: the app
container(s) and PostgreSQL (plus S3-compatible object storage for files).

```
            ┌──────────────── Clients ────────────────┐
            │ Desktop web · Mobile web/PWA · iOS · Android (Hotwire Native)
            └───────────────┬─────────────────────────┘
                            │ HTML (Turbo) / JSON (api/v1)
┌───────────────────────────▼──────────────────────────────────────┐
│ Rails app (Puma + Thruster)                                       │
│  Controllers (HTML)        Api::V1 controllers (JSON, tokens)     │
│        │                          │                               │
│        └────────► Domain operations (app/models/**) ◄─────────────┤
│                  Inventory::Ledger, Counts::Complete, …           │
│  Active Record models · Policies (Membership#can?) · Jobs         │
└───────────────┬──────────────────────────────┬───────────────────┘
                │                              │
        PostgreSQL 18 (primary)        S3-compatible storage
        + solid_queue / cache / cable  (Active Storage, private)
```

HTML controllers and API controllers call **the same domain operations**. There
is no second implementation of business rules for the API, the offline sync
endpoint, or the native apps. Native code (Swift/Kotlin) only provides device
capabilities: camera scanning, haptics, secure local persistence, push.

## 2. Domain modules (logical boundaries inside the monolith)

Conventional Rails directories are the default. A namespace is introduced only
where a domain has enough cohesive operations to justify it.

| Domain | Owns (tables) | Public interface | Depends on |
|---|---|---|---|
| Accounts / Tenancy | organizations, organization settings | `Organization`, `Current` | — |
| Identity / Access | users, memberships, roles, invitations, user_sessions, api_tokens | `Membership#can?(permission, location: nil)`, `Authorization` concern | Tenancy |
| Inventory Catalog | items, folders, categories, tags, custom_field_definitions, units, item_barcodes, lots, item_units (serials), favorites, recent views | `Item`, `Folder`, `Barcodes::Resolver` | Tenancy |
| Locations | locations | `Location` (tree) | Tenancy |
| Stock Ledger | stock_transactions, stock_movements, stock_levels | `Inventory::Ledger.post!` — **the only writer of stock** | Catalog, Locations, Access |
| Stock Counts | stock_counts, stock_count_lines, stock_count_entries, assignments, unknown scans, count_templates | `Counts::*` operations | Ledger |
| Transfers / Adjustments | adjustment_requests (+ ledger tables) | `Inventory::Adjustment`, `Inventory::Transfer`, `Inventory::Reversal` (form objects), `Inventory::AdjustmentApproval` (request → approve/reject/withdraw) | Ledger |
| Purchasing | vendors, purchase_orders, purchase_order_lines, receipts, receipt_lines | `Purchasing::Workflow`, `Purchasing::Receive`, `Purchasing::ReorderSuggestions` | Ledger |
| Pick Lists | pick_lists, pick_list_lines, reservations | `Picking::Workflow` | Ledger |
| Jobs / Checkouts | jobs, people, checkouts, checkout_returns | `Checkouts::CheckOut`, `Checkouts::CheckIn` | Ledger |
| Notifications / Alerts | alerts, notifications, push_devices | `Alerts::Evaluator`, `Alerts::Notifier` | all (read) |
| Reporting | saved_reports, exports | `Reports::*` query objects, `Reports::Exporter` | all (read) |
| Imports / Exports | imports, import_rows | `Imports::Ingest` → `Validate` → `Run`; sales imports `Imports::Sales::Parse` → `Apply` (ADR-068) | Catalog, Ledger |
| Integrations / API | api_tokens, webhook_endpoints, webhook_deliveries, offline_mutations, sync_tombstones | `Api::V1`, `Sync::Mutations`, `Webhooks::*` | all |
| Billing | organization plan/subscription columns, processed_webhook_events, `config/plans.yml` | `Plan`, `Entitlements`, `Billing::*` | Tenancy |
| Help | help articles (markdown files in `app/content/help`) | `HelpArticle` | — |
| Administration | audit_events | `Audit.record` | Access |

**Rule:** only the Stock Ledger writes `stock_levels` / `stock_movements`.
Every other domain (counts, purchasing, picking, checkouts, imports, sync) asks
the ledger to post a transaction. This is enforced by convention, by a static
guard test (`test/models/architecture_test.rb`) that fails on any stock write
outside `Inventory::Ledger`, and by the ledger tables being append-only at the
database level (triggers reject UPDATE/DELETE on `stock_transactions`,
`stock_movements`, `stock_count_entries` and `audit_events`).

## 3. Multi-tenancy

* Every tenant-owned table has `organization_id bigint NOT NULL` with a foreign
  key to `organizations`.
* Core parent tables expose a composite unique key `(organization_id, id)` and
  children reference it with **composite foreign keys**
  (`(organization_id, item_id) → items(organization_id, id)`). PostgreSQL itself
  therefore rejects a stock movement whose item belongs to another tenant, even
  if application code is wrong.
* Uniqueness is always tenant-scoped (`UNIQUE (organization_id, sku)`).
* Request flow: the `TenantPath` Rack middleware (`app/middleware/tenant_path.rb`)
  moves the `/o/<slug>` prefix from `PATH_INFO` into `SCRIPT_NAME`, so routes
  are written without a tenant segment and every URL helper automatically keeps
  the prefix. Tenant-only routes use the `TenantPath::Required` constraint.
  Then Devise authenticates the user (plus the server-side `user_sessions`
  record), and the `TenantContext` concern loads the organization by slug and
  requires an *active* membership on every request (404 otherwise; the slug is
  only a hint). Controllers look records up **through the organization**
  (`current_organization.items.find(params[:id])`), never with a bare
  `Item.find`; `test/models/architecture_test.rb` fails on unscoped lookups of
  tenant models in controllers and channels.
* `Current.organization` carries context for convenience (audit, defaults) but
  is never the isolation mechanism by itself.
* Background jobs receive `organization` explicitly as an argument and re-verify
  it; they never read `Current` from the enqueuing request.
* Turbo Stream broadcasts go through `TenantStreamsChannel`: stream names are
  signed and include the organization (and the record); every subscription
  re-checks the user's active membership and read permission.
* Active Storage: Rails' public blob routes are disabled
  (`config.active_storage.draw_routes = false`). Files are streamed through
  `AttachmentsController`, which verifies that the attached record belongs to
  the current organization, or is it (its logo), 404 otherwise, and sends
  `nosniff`, a sandboxing CSP and `private` cache headers. A logo is served
  under its own organization's path (the switcher shows every organization the
  user belongs to), and file requests don't update the user's last-used
  organization. A profile photo (`User#avatar`) is served to its owner, and
  under an organization's path to that organization's members (active or
  suspended); outside an organization's path only your own photo is served.
  `user_avatar` shows initials wherever the photo wouldn't be served (a former
  member's comments). Only variants declared for an attachment are generated.
* Cache keys for tenant data include the organization id.

**PostgreSQL Row-Level Security** was evaluated (see DECISIONS.md, ADR-004) and
deferred: correct RLS requires setting a session variable on every connection
checkout, including Solid Queue workers and Action Cable, and failure modes are
silent. Composite FKs + scoped lookups + adversarial tests give strong guarantees
without that operational risk.

## 4. Authorization

Permission-based, server-side, checked twice for stock operations:

1. Controller: `authorize! :adjust_stock` (raises → 403 / redirect).
2. Domain operation: `Inventory::Ledger.post!` re-checks the actor's membership
   permission for every affected location.

Roles are rows (`roles`) holding a set of permission strings. Five system roles
are created per organization (Owner, Admin, Manager, Member, Viewer); orgs on
plans with the entitlement can add custom roles. Memberships may be limited to
specific location subtrees; the limitation applies to reads and writes.

## 5. Stock ledger

See DATA_MODEL.md §Stock. Summary:

* `stock_transactions` – one row per business operation, with a unique
  `(organization_id, idempotency_key)`. Retrying an operation with the same key
  returns the original result; the same key with a different payload is a
  conflict (HTTP 409).
* `stock_movements` – append-only signed deltas per (item, location, lot,
  serial unit), each recording `quantity_after`.
* `stock_levels` – projection of current balance, updated in the same database
  transaction. Rows are locked with `SELECT … FOR UPDATE` in a deterministic
  order (item_id, location_id, lot_id) to prevent deadlocks and lost updates.
* Balances are reconstructable: `SUM(quantity_delta)` per key equals
  `stock_levels.quantity`. `bin/rails inventory:verify` checks this.

## 6. Frontend

Server-rendered ERB + Turbo + Stimulus + Tailwind 4 (tailwindcss-rails),
importmap. No SPA. JavaScript exists for: barcode scanning (ZXing + native
BarcodeDetector), keyboard-wedge scanner capture, offline count queue
(IndexedDB + service worker), dialogs/sheets, autosave, and small UI behaviours.

## 7. Offline & native

* PWA: the service worker caches only pages the server marks with
  `X-Offline-Cacheable` (count screens), whether loaded or fetched by a Turbo
  visit, drops them once the server stops marking them, and keeps at most 20;
  plus `/offline`, which lists the stored counts; IndexedDB holds a
  count snapshot, a barcode lookup table and a queue of mutations, each with a
  UUID, namespaced per user + organization and wiped on sign-out.
* Sync API (`/api/v1/sync/*`): snapshot, incremental changes, mutation batch.
  Mutations are idempotent by client operation id and are applied as deltas
  through the same domain operations — never last-write-wins on quantities.
* Native apps: Hotwire Native shells; native bridge components for the scanner,
  haptics, and a native durable mutation queue (Keychain/Keystore-protected
  token, on-disk queue with platform file protection).

## 8. Background work

Solid Queue (Postgres). Recurring tasks (`config/recurring.yml`, UTC):
`RecurringCountsJob` (scheduled count templates), `DailyAlertsJob` (overdue
checkouts, expiring lots, low stock sweep), `NotificationDigestJob`,
`OrganizationPurgeJob` (deletions past the 14-day grace period) and Solid Queue
cleanup. Event-driven jobs: `StockAlertsJob` and `StockWebhookJob` (after every
ledger post), `ImportJob`, `ExportJob`, `WebhookDeliveryJob`, `PushDeliveryJob`
(transport not configured yet).

## 9. Directory conventions

```
app/models/            # AR models + domain operations (Inventory::Ledger, Counts::Complete…)
app/models/concerns/   # TenantScoped, Archivable, tree helpers
app/controllers/       # HTML controllers, thin
app/controllers/api/v1 # JSON API, token auth, same operations
app/middleware/        # TenantPath (path-scoped tenancy)
app/javascript/controllers  # Stimulus
app/views/shared       # shared partials (design system)
app/content/help       # help-center markdown
native/ios, native/android
docs/
```
