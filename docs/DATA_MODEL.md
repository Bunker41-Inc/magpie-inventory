# Data model

> Status: living document. `db/schema.rb` is authoritative; this file explains intent and invariants.

Conventions

* Primary keys: `bigint` identity. Client-generated identifiers (offline) are
  carried as separate UUID columns used for idempotency, never as primary keys.
* Every tenant-owned table has `organization_id NOT NULL` + FK.
* Core parents expose `UNIQUE (organization_id, id)`; children reference them
  with composite FKs so cross-tenant references are impossible at the DB level.
* Quantities: `numeric(18,4)`. Money: `numeric(15,4)` in the organization
  currency. Never floats.
* Soft-delete is `archived_at` (catalog/locations). Ledger rows are never deleted.
* Case-insensitive uniqueness uses unique indexes on `lower(name)`.
* Trees (categories, locations) store `ancestor_ids bigint[]` (GIN-indexed) for
  subtree queries; cycles are rejected in the model under a row lock.

## Tenancy & identity

| Table | Purpose | Key constraints |
|---|---|---|
| organizations | tenant | `slug` unique; `settings jsonb` (typed accessors) |
| users | Devise accounts (confirmable, lockable, trackable) | `lower(email)` unique |
| memberships | user ↔ organization with role | `UNIQUE (organization_id, user_id)` |
| roles | named permission sets per org; `crew_screens` shows the simple store-staff screens (ADR-033), with the business type's Home buttons (ADR-067) | `UNIQUE (organization_id, key)` |
| kits / kit_lines | items used together, taken out in one go (ADR-034) | `UNIQUE (kit_id, item_id)`; quantity > 0 |
| item_groups | a product with sizes, colours or other options; `option_names` (ADR-034) | `UNIQUE (organization_id, lower(name))` |
| imports / import_rows | an uploaded spreadsheet, row by row, with its column `mapping`; `kind` items, or sales (what sold or was used, taken off stock, ADR-068), whose rows keep their item, place and result; `checksum` (SHA-256) spots the same sales file again | kind items / sales; status uploaded → validated → importing → completed / failed |
| membership_locations | optional restriction of a membership to location subtrees | unique pair |
| invitations | pending invites; token stored as SHA-256 digest | digest unique; expiry |
| user_sessions | server-side record of each sign-in; enables revocation | token digest unique |
| api_tokens | scoped, revocable, digest-stored | digest unique |
| number_sequences | per-org counters (PO-0001, item numbers) | `UNIQUE (organization_id, key)`; row-locked increment |
| audit_events | append-only audit trail | UPDATE/DELETE rejected by trigger |

## Catalog

| Table | Purpose |
|---|---|
| items | catalog entry. Name is the only required field. `item_type` (consumable / equipment), `serialized`, `track_lots`, `track_expiry`, `cost`, `price`, `min_quantity`, `reorder_quantity`, `custom_fields jsonb`, `quantity_on_hand` (cached projection maintained only by the ledger), `code` (globally unique random identifier printed on labels), `number` (per-org sequence), `item_group_id` + `variant_options jsonb` (a size/colour variant, ADR-034), `part_numbers varchar[]` (other numbers search matches) |
| item_barcodes | many codes per item. `lookup_value` is normalized (GTIN family padded to 14 digits so UPC-A/EAN-13 match). `UNIQUE (organization_id, lookup_value)` |
| categories | how people organize their list, and what counts and reports group by (nested; ADR-066) |
| tags / item_tags | free-form labels |
| units | units of measure with allowed decimal places |
| custom_field_definitions | typed custom fields (text, number, date, checkbox, dropdown, url) |
| lots | optional lot/batch with `expires_on`; `UNIQUE (organization_id, item_id, number)` |
| item_units | serialized units (one row per serial number) with status and current location; `UNIQUE (organization_id, item_id, serial_number)` |
| favorites, recent_views | per-user conveniences |

### Locations vs categories vs tags

* **Location** — a real place where stock physically sits (warehouse → aisle →
  shelf → bin, a van, a job site). Quantities live at locations.
* **Category** — how you arrange your item list, like folders on a computer,
  and what counts, reports and filters group by (a category includes the ones
  inside it). Nested; an item is in at most one category, regardless of where
  its stock is (`items.category_id`).
* **Tags** — any number of free-form labels.

## Stock ledger

```
stock_transactions 1───* stock_movements *───1 stock_levels (projection)
```

* `stock_transactions`: `kind` (adjustment, transfer, receipt, count, checkout,
  return, pick, import, reversal), `idempotency_key` + `request_fingerprint`
  (`UNIQUE (organization_id, idempotency_key)`), `user_id`, `note`, `job_reference`
  (free text, up to 60 characters, ADR-064),
  polymorphic `source` (Receipt, StockCount, Checkout, PickList, ImportJob),
  `reversal_of_id`.
* `stock_movements`: signed `quantity_delta` (≠ 0), `quantity_after`, `reason`
  (initial, receipt, usage, transfer_out, transfer_in, checkout, return,
  damage, loss, correction, count_adjustment, pick, reversal, import, found,
  and the waste reasons expired, spoiled, spilled, made_wrong),
  `item_id`, `location_id`, `lot_id`, `item_unit_id`, `unit_cost`.
  Append-only (trigger).
* `stock_levels`: `UNIQUE NULLS NOT DISTINCT (organization_id, item_id,
  location_id, lot_id)`, `quantity`, `last_movement_at`, `last_counted_at`.

### Invariants

1. `stock_levels.quantity = Σ stock_movements.quantity_delta` for the same key.
2. `items.quantity_on_hand = Σ stock_levels.quantity` for the item.
3. A serialized item's stock level at a location equals the number of its
   `item_units` with `status = in_stock` at that location.
4. Unless the organization enables negative stock, no movement may leave a
   stock level below zero.
5. The same idempotency key can never produce two transactions.
6. Stock is written only by `Inventory::Ledger`.

### Policies

| Topic | Policy |
|---|---|
| Negative quantities | Rejected by default; org setting `allow_negative_stock` permits them (logged). |
| Serialized uniqueness | Serial unique per item per org; a unit is in exactly one place (a location, checked out, or retired). |
| Unit conversions | Each item has one stock unit. Purchase lines may carry a pack multiplier (`units_per_package`) converted at receipt. Changing an item's unit is blocked once it has movements. |
| Partial transfers | A transfer moves the requested quantity atomically; a multi-line transfer either fully posts or not at all. |
| Failed operations | Raise; nothing is written (single DB transaction). |
| Corrections | "Set quantity" posts a delta movement with reason `correction` and a required note. |
| Reversals | A posted transaction can be reversed once by a new `reversal` transaction with negated movements; originals are untouched. |
| Approvals | With `require_adjustment_approval`, adjustments by members without `stock.approve_adjustments` (above the optional unit threshold) become `adjustment_requests`; nothing is written to the ledger until approval. See below. |
| Archived items | Cannot receive new movements except zeroing/corrections; history retained. Restorable. |
| Concurrency | Rows locked in deterministic order; `quantity_after` computed under lock. |

## Stock counts

* `stock_counts`: `number`, `name`, `status` (draft → in_progress → in_review →
  completed | voided), `scope jsonb` (location_ids, category_ids,
  item_ids), `blind`, `count_type` (full, partial, cycle, recount),
  `snapshot_at`, `due_on`, `recount_of_id`, `count_template_id`,
  `completed_transaction_id`. Scope may also hold `not_counted_days` (stock whose
  `stock_levels.last_counted_at` is older, or never counted). Results recorded at
  completion (Counts::Results): `matched_lines_count`, `adjusted_lines_count`,
  `net_adjustment_value`, `gross_adjustment_value`.
* `stock_count_lines`: one per (item, location, lot) in scope. `expected_quantity`
  snapshotted at start, `counted_quantity` (derived from entries of the current
  `round`), `counted_at`, `status` (pending, counted, recount_requested,
  resolved), `resolution` (adjust, keep_book), `added_during_count`.
* `stock_count_entries`: append-only. `mode` (add, set), `quantity`,
  `client_uuid` (idempotency, `UNIQUE (organization_id, client_uuid)`),
  `source` (scan, manual, offline), `recorded_at` (skew-corrected), `round`.
* `stock_count_assignments`, `count_templates`.
* `stock_count_unknown_scans`: codes that matched nothing, each with `quantity`, `location`, `user`, `client_uuid`;
  `status` open → created / linked / dismissed. Naming a code adds one entry per scan (`client_uuid`
  `found-code:<scan id>`, credited to the scanner) — Counts::FoundCodes.

### Reconciliation (delta-based)

For each counted line:

```
book_at_count   = expected_quantity + Σ movements in (snapshot_at, counted_at]
variance        = counted_quantity − book_at_count
adjustment      = variance        (posted as a delta to the live balance)
```

Movements after `counted_at` are already in the live balance and are preserved.
Movements during the window in which the line was being counted
(`first entry … last entry`) flag the line *needs attention*; the reviewer must
accept or request a recount. Only users with `approve_counts` can complete.
Completion posts one ledger transaction with idempotency key
`stock-count:<id>:complete`. Completed counts are immutable; corrections are
made by reversing the completion transaction.

## Business workflows (later phases)

* Adjustment approvals: `adjustment_requests` (pending → approved / rejected /
  cancelled). Stores the requested change as entered (`change`, `quantity`),
  the quantity at request time (`quantity_before`) and the signed difference to
  apply (`quantity_change`, never 0), plus reason, note, `job_reference` (carried onto the transaction), lot (existing `lot_id`
  or a new `lot_number` created on approval), serial numbers to add or unit ids
  to remove, and `source` (web, api, offline, item_create). `UNIQUE
  (organization_id, idempotency_key)` makes submission retries safe; approval
  posts one ledger transaction with key `adjustment-request:<id>`, `source` =
  the request, and links it in `stock_transaction_id` (CHECK: approved ⇒ linked;
  decided ⇒ `decided_at`). Composite tenant FKs to items, locations, lots
  and stock_transactions.
* Purchasing: vendors, purchase_orders (draft → pending_approval → approved →
  ordered → partially_received → received / closed / cancelled),
  purchase_order_lines, receipts (idempotency key), receipt_lines (`lot_id`;
  `item_unit_ids` for the serial units that arrived, ADR-030).
* Pick lists: pick_lists (draft → ready → picking → completed / cancelled;
  optional `job_reference`, carried onto the completing transaction),
  pick_list_lines (`lot_id` for lot-tracked items, set first-to-expire-first when
  the list is made ready, which splits a line per lot), pick_list_line_units (the
  serial units picked on a serialized line, `UNIQUE (pick_list_line_id,
  item_unit_id)`), reservations (made for a pick list when it's ready, so
  `pick_list_id` is required). ADR-030.
* Checkouts: people, checkouts (to a person, `person_id` required; out → partially_returned →
  returned / lost), checkout_returns. The jobs table was removed in ADR-064.
* Alerts & notifications: alerts (deduplicated by `dedupe_key` while open),
  notifications (per user), push device tokens.
* Reporting & data: saved_reports, export_jobs, import_jobs, import_rows.
* Integrations: webhook_endpoints, webhook_deliveries, devices,
  offline_mutations (`UNIQUE (organization_id, client_operation_id)`).
