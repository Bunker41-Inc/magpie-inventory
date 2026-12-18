# Architecture decision records

Short ADRs. Each records context, decision, and consequences. Reversible
product assumptions are listed at the end.

## ADR-001 Ruby 3.4 (3.4.13) + Rails 8.1.4.1
* Context: latest Rails is 8.1.4.1 (verified 2026-11-11). Ruby 4.0.1 exists locally but its build is broken (missing libgmp) and Ruby 4.0 gem compatibility is still settling. Ruby 3.4.8 is the latest 3.4 security release.
* Decision: Ruby 3.4.8 (.ruby-version, Dockerfile), Rails 8.1.4.1.
* 2026-11-23: Ruby 3.4.13 (released 2026-11-18) for CVE-2026-132825 and six other memory-safety fixes in the regexp
  engine and string case conversion; Brakeman 8.1.1 flags 3.4.0–3.4.12. Stay on the latest 3.4 patch release.
* Consequence: plan a Ruby 4.0 upgrade once the ecosystem (pg, nokogiri, bootsnap) is verified.

## ADR-002 Modular monolith, conventional directories
One Rails app, one Postgres. Domains are namespaces under app/models (Inventory::, Counts::, Purchasing::…) only where they own several operations. No service-object base class.

## ADR-003 Path-scoped tenancy (`/o/:org/...`)
* Context: tenant context could live in the session, a subdomain, or the path.
* Decision: the path. Every tenant request carries `/o/<slug>`; membership is re-verified each request. How the prefix is handled: see ADR-015.
* Why: deep links (emails, notifications, QR codes, native deep links) always identify their tenant; multiple tabs in different orgs work; no wildcard DNS/TLS needed.
* Consequence: org switching = navigating to another org's root. Slugs are unique and validated against reserved words.

## ADR-004 No PostgreSQL RLS (yet); composite FKs instead
* Context: RLS needs `SET app.org_id` on every connection checkout (web, Solid Queue, Action Cable). A missed SET silently returns zero rows or, with permissive policies, everything.
* Decision: defer RLS. Defense in depth via (1) scoped lookups through `current_organization`, (2) composite foreign keys `(organization_id, x_id) → parent(organization_id, id)` so the DB rejects cross-tenant references, (3) tenant-scoped unique indexes, (4) adversarial request tests.
* Revisit when: a dedicated read-replica/reporting path or external DB access appears.

## ADR-005 Append-only ledger with projections
* Decision: `stock_transactions` + `stock_movements` (append-only, enforced by trigger) and `stock_levels` / `items.quantity_on_hand` projections updated in the same DB transaction by `Inventory::Ledger` only.
* Concurrency: rows locked `FOR UPDATE` in deterministic order (stock_levels by item/location/lot → item_units by id → items by id). Proven by multi-connection tests (no oversell, no lost update, no deadlock).
* Idempotency: unique `(organization_id, idempotency_key)`; the transaction row is inserted first so duplicates serialize on the index; same key + different payload = conflict.
* Not event sourcing: other domains are ordinary CRUD.

## ADR-006 Devise for authentication
* Purpose: registration, confirmation, recovery, lockout, remember-me, timeouts. Alternative: Rails 8 authentication generator (no confirm/lockable/registration; more code to own). Devise 5.0.4 is actively maintained, widely audited.
* Hardening: paranoid mode, 12-char minimum passwords, lockable (10 attempts), 2h reset window, 12h idle timeout, server-side `user_sessions` for listing/revoking sessions, Rails `rate_limit` on auth endpoints.

## ADR-007 Hand-rolled permission policy instead of Pundit/CanCanCan
* Decision: `Permissions` vocabulary + `Role#permissions` (string array) + `Membership#can?(permission, location:)`. Controllers call `authorize!`; domain operations re-check.
* Why: permissions are data (custom roles), plus location restrictions — a policy gem would be wrapped anyway. ~100 lines we fully control.

## ADR-008 Dependencies
| Gem | Purpose | Alternatives | Why not Rails alone | Notes |
|---|---|---|---|---|
| devise 5.0 | auth | Rails auth generator | see ADR-006 | maintained (heartcombo) |
| rqrcode 3.2 | QR generation | chunky_png-based libs | Rails has no QR encoder | pure Ruby |
| prawn 2.5 + prawn-table | PDFs (labels, POs, pick lists, reports) | wicked_pdf/grover (headless browser) | no PDF in Rails; Prawn needs no browser binary | maintained |
| caxlsx 4.5 | XLSX export | CSV only | customers expect Excel | maintained (caxlsx org) |
| roo 4.0 | XLSX import | creek | read XLSX for imports | maintained |
| rotp 6 | TOTP MFA | devise-two-factor | small, audited primitive; we own the flow | maintained |
| aws-sdk-s3 | Active Storage S3 service | — | required by Active Storage S3 | require: false |
| image_processing | variants (libvips) | — | Rails default | — |
Code 128 barcodes are encoded in-house (`Barcodes::Code128`, ~100 lines, tested by round-trip decoding) instead of adding barby.

JS (importmap, vendored): `@zxing/browser` (+ `@zxing/library`) for camera decoding. Chosen over html5-qrcode (self-described maintenance-only). The native `BarcodeDetector` API is used as a fast path when available.

## ADR-009 structure.sql
Triggers and NULLS NOT DISTINCT indexes require `schema_format = :sql`. Solid Queue/Cache/Cable databases keep `schema_format: ruby` (configured per database).

## ADR-010 Search: PostgreSQL only
`tsvector` generated column + `pg_trgm` + exact normalized barcode/serial lookups. No Elasticsearch until benchmarks require it.

## ADR-011 Quantities and money
`numeric(18,4)` quantities, `numeric(15,4)` money, BigDecimal in Ruby; floats are rejected by the ledger. Unit precision (`units.decimal_places`) is enforced per item; items without a unit count in whole numbers.

## ADR-012 Users are anonymized, not deleted
Ledger/audit rows reference users without ON DELETE; account deletion scrubs personal data and keeps a "Deleted user" stub so history stays attributable.

## ADR-013 Delta-based count reconciliation
Expected quantity snapshotted at count start; at review, `book_at_count = snapshot + movements between snapshot and the line's count time`; adjustment = counted − book_at_count, posted as a delta (never "set to counted"). Movements during a line's counting window flag it for a decision. Rationale: preserves legitimate concurrent transactions.

## ADR-014 Background jobs carry the tenant explicitly
Jobs take `organization` (GlobalID) as an argument and verify membership/permissions of the acting user at execution time. They never read `Current` from the request.

## ADR-015 Tenant prefix handled by Rack middleware (amends ADR-003)
* Context: a `scope "/o/:org"` route block forces every URL helper call to pass the slug and makes shared partials (used inside and outside tenants) awkward.
* Decision: `TenantPath` middleware moves `/o/<slug>` from `PATH_INFO` into `SCRIPT_NAME`. Tenant routes are written without the segment (constraint `TenantPath::Required`); Rails URL helpers automatically keep the prefix during a request. `TenantContext` still verifies an active membership on every request.
* Consequence: code outside a request (mailers, jobs) builds tenant URLs explicitly with `TenantPath.prefix(org)`. Tests pass `script_name: "/o/<slug>"`.

## ADR-016 Billing via Stripe Checkout + Customer Portal, plans as configuration
* Decision: plans, limits and features live in `config/plans.yml`; Stripe Price ids come from the environment. Subscription signup uses Checkout Sessions (mode `subscription`), changes/cancellation use the Customer Portal, state changes arrive only through signed webhooks (deduplicated in `processed_webhook_events`). `Stripe::StripeClient` instances, restricted API key recommended. Billing is hidden until configured.
* Not done: Stripe Tax (needs registrations first), usage-based pricing, invoices UI beyond the portal.
* Limits apply on create only; existing data is never blocked or deleted when a plan shrinks.

## ADR-017 Vendored DejaVu fonts for PDFs
Prawn's built-in fonts are Latin-1 only; item names in Polish, Greek, Cyrillic or with symbols (°, ×, ½) failed. DejaVu Sans (permissive license, `vendor/fonts`) is embedded by `PdfDocument`. CJK still needs a CJK font if customers require it.

## ADR-018 Integrations through signed outgoing webhooks first
* Decision: instead of building QuickBooks/Shopify/Slack connectors now, publish domain events (stock changes, low stock, PO and checkout events) as HMAC-SHA256 signed webhooks with timestamp, exponential retries (8 attempts) and auto-disable. URLs must resolve to public addresses (checked on save and at delivery) to prevent SSRF.
* Consequence: Zapier/Make/custom code can integrate today; first-party connectors remain future work.

## ADR-019 Offline writes are deltas with client ids
* Decision: offline operations (count entries, adjustments, moves) carry a client UUID, the device time and — for "set quantity" — the last quantity the device saw. The server applies them through the same domain operations, stores each outcome in `offline_mutations`, and returns `applied | conflict | rejected`. No last-write-wins on quantities.
* The service worker caches only responses the server marks `X-Offline-Cacheable` (count screens, scan) plus `/offline`, one copy per page whatever its query string (ADR-047); IndexedDB data is namespaced per user + organization and cleared on sign-out.

## ADR-020 Push notifications deferred
The notification model, preferences and a `PushDeliveryJob` exist, but no APNs/FCM transport is wired: it needs per-environment credentials and device testing that could not be done here. In-app and email notifications cover every alert meanwhile.

## ADR-021 Adjustment approvals: requests that apply a recorded difference
* Who waits: members without `stock.approve_adjustments` at the location, when `require_adjustment_approval` is on and the change is larger than the optional threshold. The threshold is in **units** (like `count_variance_tolerance`), because many organizations don't record costs. Approvers' own changes post directly, so a one-owner organization never deadlocks.
* What's covered: add/remove/set via the form, API, offline sync, and new-item starting stock. Counts (own review), receiving, picking, check-outs and moves are unaffected.
* Approval applies the **difference recorded at request time**, posted by the approver as a normal adjustment (`source` = the request, note names the requester). "Set to 8" requested at 10 removes 2 even if a delivery arrived meanwhile (same principle as ADR-013). A stale "set" (number moved on before submitting) is refused at submission, like the ledger does.
* Submission re-checks what the ledger would (permission, available stock, lot, serial units), so problems surface immediately; approval can still fail (e.g. stock used meanwhile) and leaves the request pending with the reason.
* Self-approval follows the existing `allow_self_approval` setting (shared with purchase orders).
* Offline sync reports a pending request as `applied` with `data.approval_status = "pending"`: the iOS/Android queues retry unknown statuses forever, so a new status would wedge them.
* Bulk approval (Waiting list → Approve selected, up to 100): each request is approved in its **own** transaction, oldest first, rather than all-or-nothing. One request failing (stock used meanwhile, the approver's own) shouldn't block a reviewer's other decisions, and oldest-first matches the order people asked. Failures stay pending and are listed. Requesters get one notification per batch, not one per request; webhooks and audit events stay per request. There is no bulk reject: a rejection needs a reason specific to the request.
* Rejected alternative: storing "set" literally and re-checking the expected quantity at approval. It would fail on every busy item and push approvers into rejecting good corrections.

## ADR-022 Accessibility with Turbo: announcer, focus on page change, aria-invalid
* Turbo swaps `<body>` instead of loading pages, which hides two things from assistive technology: live regions
  arrive already filled (so toasts weren't read), and nothing signals a new page. `lib/accessibility.js` adds a
  permanent `#announcer` (polite + assertive) used by toasts and anything else that changes without a page load, and
  after each Turbo render moves focus to `<main>` (or the page's autofocus field) and announces the title.
* A form returned with errors (Turbo renders it by morphing, because it is the same URL) focuses its error summary.
  Morph renders not caused by a form submission are live refreshes and never move focus.
* Invalid fields get `aria-invalid="true"` through `field_error_proc` instead of Rails' wrapper `div`, which had no
  meaning and broke flex layouts.
* Error toasts stay until dismissed (WCAG 2.2.1); notices pause while hovered or focused.
* Audit runs in CI by crawling links rather than listing URLs, so new screens are covered by default
  (`test/system/accessibility_test.rb`, ACCESSIBILITY.md).
* Rejected: a client-side router-style focus library (more JS than the problem needs); announcing every Turbo Stream
  update (too noisy; screens that need it already have their own live regions).

## ADR-023 Counting-first product
* Positioning: the product leads with counting (the clearest gap versus Sortly: 250-line counts, flag-only handling
  of stock moving during a count, manual offline mode). Navigation, the dashboard, first run, landing page and help
  put counting first; everything else stays available.
* **First count without a catalog.** Unknown codes keep quantity, place and counter. Naming one (new item or link)
  counts every saved scan, credited to whoever scanned, at the time they scanned — no rescans. Works while counting
  and in review. A new item's line starts at zero and is pre-resolved "adjust" (a person just confirmed it exists);
  links to existing items keep the normal difference review. Linking to serial- or lot-tracked items is refused
  (they need serials / a lot). Rejected: auto-creating items from unknown codes (unnamed junk in the catalog).
* **New organizations start lean**: only lots/serials where the use case needs them. Stored at creation; older
  organizations without stored features keep the old use-case defaults, so nobody loses a module.
* **Accuracy** = counted lines whose records were right ÷ counted lines; "right" = difference within the
  organization's tolerance, or the reviewer kept the book quantity (the count was wrong, not the record). Recorded
  at completion with lines adjusted and net/gross value at item cost, because recomputing later drifts as stock
  moves. Gross value is shown because a near-zero net can hide large offsetting errors.
* Hardware and native scans are never de-duplicated on the web (each trigger pull is a deliberate scan); the 1.5 s
  window applies to the web camera only, which sees one barcode many times a second.

## ADR-024 Multi-site trust, not feature count
* Context: Magpie's customers are operations teams that count stock across several sites: vans, buildings, stores.
* Decision: the promise is "know what you have at every site, and trust the number". Work that serves it (every site
  at once, accuracy over time, count → order → PO → receive) comes before breadth for its own sake.
* Never copy competitors' text, UI or artwork; match outcomes.

## ADR-025 Minimum by location
* Context: multi-site teams (ADR-024) need a minimum per van, building or store; one `min_quantity` per item covered
  only the organization's total.
* Decision: `reorder_levels` holds a minimum and optional reorder quantity for one item at one location. The location's
  stock includes everything inside it (`ReorderLevel::ON_HAND_SQL`: stock levels whose location is it or a descendant),
  so a minimum on a van covers its bins and one on a warehouse covers its shelves. The item's `min_quantity` stays the
  organization-wide minimum; both are checked, independently.
* Low means on hand ≤ minimum and out means ≤ 0, as for items. Alerts are keyed `low_stock:<item>:at:<location>` /
  `out_of_stock:…`, carry `data.location_id`, go only to members who can manage stock *at that location*, and are hidden
  from restricted members who can't see it. `item.low_stock` webhooks add `location_id` and `location`. Saving a level
  re-checks straight away; removing it or archiving its location closes its alert.
* Reorder suggestions: each low location gets its own line (its reorder quantity or the shortfall, never the item's
  organization-wide reorder quantity, which is sized for every location together), net of open PO lines shipping to
  it or inside it, and drafts ship there. The organization-wide line counts those planned quantities as incoming, so the
  same shortage isn't ordered twice.
* Shown on the item page only when the organization has more than one active location (or a level exists). Also in the
  dashboard, the low-stock filter and report (with a location filter), the API (`GET /items/:id` → `minimums`,
  `PUT/DELETE /items/:id/minimums/:location_id`), import ("Minimum at this location") and the full export.

## ADR-026 Counting and ordering in packs
* Context: stock arrives and sits in cases; counting "3 cases of 12" as 36 by hand is slow and error-prone (Trakr counts
  by "Each or Case").
* Decision: `item_packs` (name, units per pack, one marked for ordering). Stock, counts and the ledger stay in the item's
  own unit; a pack only multiplies what's entered or scanned. A pack's size is more than 0, not 1, and fits the unit's
  decimal places.
* A barcode can belong to a pack (`item_barcodes.item_pack_id`): scanning it counts one pack × "each scan adds". The
  server finds the pack from the scanned code whether it resolves the code or the device already matched it to a line,
  so web, offline replay, API and native scans agree; the offline snapshot carries pack barcodes so the device shows the
  same number.
* "Count in packs" sends `packs: { "<pack id>" => n, "each" => loose }` with mode set; the server computes the total and
  ignores any client quantity. The breakdown is kept on the entry (`stock_count_entries.packs`). Not for serialized items.
* Purchase orders: a line defaults to the item's ordering pack (units per package); reorder drafts order whole packs,
  priced per pack (unit cost × pack size). Removing a pack makes its barcodes count one at a time; past entries keep their
  breakdown.

## ADR-027 Every site at once, and move before you buy
* Context: multi-site teams (ADR-024) need to see every site together and should move spare stock before buying more.
  Trakr shows one location at a time.
* Every site (`/sites`, `Locations::Overview`): the columns are the top-level locations the member can see (for a
  restricted member, their permitted locations that aren't inside another permitted one), or the locations inside the
  one being looked at. With a single top-level location, its insides are the columns. A column includes everything
  inside it. Each site shows items stocked, their value (with cost permission), and minimums inside it that are low or
  out. Rows are items stocked or with a minimum in these sites; a cell shows the quantity, the minimum set exactly at
  that site, and Low/Out when any minimum inside the site is at or below it.
* Move before you buy (`Inventory::Rebalance`): for each location below its minimum (net of what's on order), stock is
  planned to move from elsewhere. Stock can leave a place when every minimum around that place, apart from ones that
  also cover the destination, stays above its minimum (one step above it, so the source doesn't become low), and it
  isn't actively reserved. Stock with no minimum around it can all move; stock inside the destination can't. The biggest
  piles go first and deeper destinations are planned first, so a move into a room also counts for its building. Only
  locations the member can see are used. The organization-wide minimum is unaffected, since moves don't change totals.
* Reorder suggestions treat planned moves as incoming, so only what moves can't cover is bought. `?moves=off` buys
  everything. Nothing is stored: the plan is recomputed, and "Make selected moves" recomputes before moving (one
  transfer per move, idempotent), so a second submit moves nothing. Serialized items link to the move page to choose
  units.
* A location filled exactly to its minimum is still "low" (≤), as before. Reorder suggestions no longer re-order what's
  on order when it fills a location exactly to its minimum.
* Superseded by ADR-071 for reserved stock: pick lists, the only thing that reserved it, were removed.

## ADR-028 From a finished count to an order
* Context: a count tells you what's low. Trakr exports a spreadsheet to order from. Magpie should go from the count to
  draft orders to receiving in the app, and remember deliveries that came up short.
* A completed count's page offers *What to order* (`/counts/:id/order`, `Counts::OrderPlan`, purchasing permission and
  feature). It shows the reorder suggestions (`Purchasing::ReorderSuggestions`, including moves before buying,
  ADR-027) for what the count covered: a location minimum when the count counted the item there or inside it, the
  organization-wide minimum when it counted the item at all. Lines are grouped by vendor, with the minimum, what was
  counted (in that place), on order and to order. Only completed counts, because stock changes at completion.
* "Create draft orders" makes one draft per vendor and ship-to (as *What to reorder* does), only for this count's lines,
  and the drafts remember it (`purchase_orders.stock_count_id`). The count and the order link to each other.
* Short deliveries: closing an order records each line's outstanding quantity as `quantity_short` (in packages, like
  `quantity_ordered`) and in the audit event, so the order shows what didn't arrive, and the purchase-order report
  counts lines short. Closed orders don't count as on order, so a still-needed shortfall comes back in the
  suggestions. Receiving can close the order in the same step ("Nothing more is coming"), for people who can manage
  purchasing.

## ADR-029 Support access with the owner's consent
* Context: helping pilot teams means seeing their data, without asking for anyone's password and without standing
  access to every customer.
* Owners only, in *Settings › Support access*, grant access for 1, 3 or 7 days (`support_grants`), *view only*
  (`stock.view_cost reports.view audit.view` on top of what every member sees) or *view and make changes* (every
  permission except `members.manage billing.manage api.manage data.export`). One open grant at a time; granting again
  replaces it; *End access now* revokes it and ends open sessions. Granted, revoked, started and ended are audit
  events.
* Staff are users with `users.staff`, set only from the console (`support:staff` / `support:unstaff`). `/support`
  lists organizations with an active grant (404 for everyone else). Opening one requires a reason and, in production
  (`config.x.support_requires_two_factor`), two-factor sign-in; it records a `support_sessions` row, emails every owner
  (whatever their notification settings) and leaves each an in-app notice.
* Inside, `User#membership_for` returns a stand-in membership (never saved, read-only) with a "Magpie support" role,
  only while the session is open and the grant active, so permission checks, the ledger and background jobs work
  unchanged and access ends the moment the grant expires or is revoked. Changes are recorded under the staff
  member's own user, audit events carry `support_session_id`, and nothing is written to their account for the
  organization (no last-used organization, no membership). A banner shows the session and a *Leave* button. Owners see
  the latest visits, with reasons, on the settings page.

## ADR-030 Lots and serial numbers through receiving and picking; what a job used
* Context: building a large demo account showed three gaps. Receiving never asked for serial numbers, so a purchase
  order for serialized items couldn't be received (the ledger refused the units). Pick lists never recorded a lot or
  serial number, so a list with lot-tracked or serialized items couldn't be completed. And job cost counted a tool's
  check-in as stock handed back while ignoring its check-out, so jobs that borrowed tools showed negative cost.
* Receiving: each serialized line needs one serial number per unit arriving (typed, or scanned: scan mode `receive`
  adds to the line whose Scan button was pressed; a keyboard scanner types into the box). New serials become units;
  one that exists and is retired or lost comes back into stock (a rebuilt core returning); one in stock or checked out
  is refused. The units are kept on the receipt line (`receipt_lines.item_unit_ids`) and shown on the order. Lot
  lines take an expiry date (for items that track expiry), which a new lot gets and a lot without one is given; a lot
  with a different date is refused rather than changed. Lot numbers match whatever their case.
* Picking lots: when a list is made ready, a lot-tracked line without a lot is split into one line per lot, first to
  expire first (FEFO): expired lots are skipped and so is what other ready or picking lists will take. A shortfall
  stays on the last lot and shows as short when picked; with no lot in stock the line keeps none and the picker
  chooses one. The picker can switch a line to another unexpired lot (the one actually on the shelf); what's picked
  from a lot across the list can't be more than it holds. Lot labels can be scanned. The printed sheet shows each
  line's lot. Splitting at ready (rather than keeping allocations under one line) keeps picking, reservations, the
  sheet and completion one lot per line.
* Picking serial numbers: serialized lines are picked unit by unit (`pick_list_line_units`), scanned or chosen from
  the units in stock where the line picks from; a unit can't be on two open lists. Typed quantities are refused for
  these lines. Completion moves or removes exactly the picked units.
* Job cost (`Job#consumption`): parts used on the job and pick lists that took stock out for it, less unused parts
  handed back with a stock update. Tools checked out to the job are lent, not used: check-outs and check-ins are left
  out (open ones show as tools out), and so are moves to the job's site or bay (the later use counts). Reversed
  changes don't count. Cost is the unit cost the ledger recorded at the time, so a later price change doesn't rewrite
  finished jobs.
* Rejected alternatives: asking for serial numbers only after receiving (stock would arrive without units, breaking
  the ledger's serial invariant); choosing lots only at completion (the picker would find out at the end, which is
  what this replaces).
* Superseded by ADR-064 for job cost: jobs were removed; a job reference on the stock change replaces them.
* Superseded by ADR-071 for picking: pick lists were removed.

## ADR-031 Long dropdowns are searchable lists
* Any `select.input` with more than 10 options becomes a button that opens a searchable list
  (`searchable_select_controller`, attached by `lib/long_selects.js`, which also watches for selects added later). A
  popover under the field on wider screens; a full-screen sheet on phones, so the list has room above the keyboard.
  Search ignores case and accents and matches every word, optgroup names included. Location paths that don't fit the
  field drop their start ("… › Aisle 08 › Shelf B"), the part that tells shelves apart.
* The native select stays in the form, hidden and out of the accessibility tree, as the source of truth: choosing sets
  it and fires `input` and `change`, so autosubmit, `navigate` and the counting and picking controllers work unchanged,
  and a value set from code shows on the button. A required one that's left empty shows "Choose one from the list."
  and takes the focus (a hidden select can't show the browser's bubble).
* Opt out with `data-search="off"`, opt in below the threshold with `data-search="on"`. Browsers without the popover
  API keep the native select. Items stay on the server-backed item picker (`shared/_item_picker`): 30,000 parts are
  searched, not listed.
* Rejected alternatives: a JS select library (a dependency for one pattern, and most restyle the field); replacing
  each select in its view (hundreds of call sites, and every new form would have to remember).

## ADR-032 What a simulated usability test changed
* **Context.** Five simulated first-time users (a low-tech plumber on a small phone, a kitchen manager on a phone in
  dark mode, a careful office manager on a desktop, an HVAC operations lead who lives in spreadsheets, and a facilities
  supervisor on a tablet at 125% text) signed up and did the same five tasks: set up, add places, add three things,
  count a place, move stock, plus one goal of their own. All 30 tasks were finished, 6 with a struggle; SUS 50–75,
  60.5 on average. Every one of them was told "N lines not counted yet" after counting every line.
* **Counting.** "Done counting" sends anything still on the device first and words its warning from the live
  progress; the tabs follow it too. People who approve counts aren't told to wait for "a reviewer": they finish,
  then see the differences with the next step at the top (what's left to decide, **Use all counts**, or **Finish and
  update stock**). Plain words throughout: Expected, not Book; **Keep 40**, not Keep book; typing first, scanning
  folded under "Have barcodes?". Nobody is notified about a count they started or submitted.
* **Moved stock keeps its count date** (`Inventory::Ledger#carry_count_dates!`): stock moved into a place that held
  none was counted where it came from. Before, moving freshly counted stock made the item "never counted".
* **Import.** A place named on its own ("Shelf A1") is the one already built anywhere in the tree when exactly one
  matches; two matches make the row a problem instead of a guess (`Imports::LocationResolver`). Headers are matched by
  their words when no synonym fits ("Qty On Hand", "Reorder At", "Part No."), and with no Name column the description
  names items. A preview checked before items or places changed is checked again.
* **Places and items.** A place's type is guessed from its name (`Location::KIND_HINTS`, shared with the form), several
  can be added at once, and adding one inside another goes back to the parent. New items can come in cases on the add
  form, remember the last place used, and default elsewhere to the main place (`Organization#main_location`, the
  first top-level one) instead of the first bin by name. Example places at setup are opt-in. "Restaurant or kitchen"
  and "Facilities & maintenance" are business types of their own.
* **Rejected.** A separate one-tap "count and apply" for owners: the differences are worth one look, and the top panel
  already makes it one more tap. Box/case units by default: a case is a pack (ADR-026), and the add form now says so.
* Superseded by ADR-072 for example places: they're on unless turned off, inside a place named after the business.

## ADR-033 Crew screens for store staff
* Superseded in part by ADR-069: the Waste report is now the Waste and write-offs view of Stock movements.
* **Context.** Cafés, restaurants and other multi-store food businesses have hourly shift staff who count, throw things
  out and take in deliveries, often on a shared back-room tablet, with little training and high turnover. The full
  app shows them numbers, reports and settings they don't need.
* **Decision: a role setting, not a separate product.** `roles.crew_screens` changes what people *see*; permissions
  still decide what they can do or open (`Membership#crew_screens?`, the `crew_screens?` helper). Owners always get the
  full app. A built-in **Crew** role (counts.perform, stock.adjust, stock.move, purchasing.receive) has it on and was
  added to every existing organization; any other role, built-in or custom, can switch it on in Settings › Roles.
  Cafés (a new business type) and restaurants invite people as Crew by default.
* **What crew see.** Home is *Today* (`Crew::Today`): counts they can do now, counts they've sent for review, big
  buttons for Log waste, Delivery arrived, Move stock and Find an item, lots expiring within 3 days (an expired one can
  be thrown out from there), and today's waste. The menu (sidebar, More sheet, native More page) is those jobs plus
  Items. The tab bars stay Home · Items · Scan · Counts · More on every platform, because the native tabs are fixed
  in the apps; the native tabs reach the crew screens through `/go/...` with no app update.
* **Waste** (`WasteController`) is a removal through `Inventory::Adjustment` with one of four new reasons (expired,
  spoiled "went bad", spilled, made_wrong), so approvals, lots (first to expire chosen), negative-stock rules and
  idempotency all apply. Distinct reasons rather than one "waste" reason plus a note, so the **Waste** report and
  approval requests carry why without parsing text; they're valid removals anywhere but only offered on the waste
  screen. The report values waste at the cost it left stock at (`unit_cost`, else the item's cost).
* **Deliveries** reuse what exists: orders shipping to the person's places open the receiving screen; anything
  without an order goes through Update stock ("Add what came in"), which comes back to Delivery arrived for the next
  item (`return_to=deliveries`, a fixed token rather than a URL).
* **One screen in the native apps.** Choosing an item and a scan's result on the same page update it in place
  (`lib/native_in_place.js`, `visitFromScript`); saving waste is a `replace` visit, so entries never stack screens.
* **Blind counts by default** while anyone uses crew screens (new counts and schedules); still a checkbox.
* **Not yet.** A shared tablet with quick PIN switching between crew (needs device enrollment, lockouts, short
  sessions); logging waste offline; undoing your own waste entry (a manager reverses it today); renaming the native
  tabs for crew (needs an app release).

## ADR-034 Industry presets, and what each industry needed
*Superseded in part by ADR-067: roles no longer choose their own crew Home buttons.*

* **Context.** Crew screens (ADR-033) were built for cafés. Warehouses, trades, construction, auto repair, salons and
  spas, and clothing and shoe stores have the same split between a manager and frontline staff, but different everyday
  jobs, words and gaps: variants for clothing, back-bar usage for salons, parts on jobs and vehicles for auto repair.
* **Presets are data** (`Organizations::Presets`): per business type, the setup tile and icon, starting places and
  folders, starter and legacy modules, the frontline role's name (Technician, Store staff, Floor staff, Service staff,
  Field crew, Crew), its default buttons, what writing stock off is called and why it happens (food waste, salon waste,
  shop damage and loss, general), what using stock is called (on a job, for a service), and whether jobs carry
  vehicles. `Organization::USE_CASES`, `STARTER_FEATURES`, `FEATURE_DEFAULTS` and `CREW_USE_CASES` derive from it.
  New types: Clothing & shoes, Salon & spa, Plumbing/HVAC/electrical, Construction, Auto repair & body.
* **Starter modules (amends ADR-023).** Trades and construction start with jobs and check-outs, auto repair with jobs:
  their frontline work runs through them. Everyone else still starts counting-first.
* **Buttons per role** (`roles.crew_jobs`, `Crew::Jobs`): write off, use stock, pick an order, delivery arrived, move,
  restock my van, check out and return a tool, find. Empty means the business type's set; "none" is stored for none.
  A button shows only when the person can do the job there (module on, permission held). The built-in Crew role also
  picks and checks tools out (permissions widened by migration; it was new and unreleased).
* **Use stock** (`UsageController`): job first (kept in the session while several parts are logged), then the item or
  a **kit**; "Brought back unused" puts stock back with the job. Through `Inventory::Adjustment` ("Used or sold" /
  "Returned"), so job costs, approvals and lots apply. **Kits** (`kits`, `kit_lines`) are service recipes and job kits:
  one removal per line, all or nothing, lot lines from the first lot to expire, editable amounts per use. Serial-
  numbered items can't be in a kit.
* **Restock my van** (`RestockController`): places with their own minimums (ADR-025), vans first; per line the
  shortfall or reorder quantity, from the place this person can move from with the most spare, through
  `Inventory::Transfer`. "None spare" is said, not hidden.
* **Sizes and colours** (`item_groups`, `items.item_group_id`, `items.variant_options`, `Items::Variants`): each
  variant stays an ordinary item, so counting, scanning, minimums, POs, reports and the API need no change. Made in one
  go (up to 200), shown as a grid by place, starting stock typed into the grid (a "set" adjustment each, with a note),
  new values added later, renaming renames the variants. Import groups variants by Handle/Style or name with Option
  or Size/Colour columns, carries Shopify's blank titles and option names from a product's first row, and skips its
  image-only rows. Rejected: a separate variant table under one item (every stock path would need it).
* **Sales import** (`sales_imports`, `Sales::Parse`, `Sales::Apply`): a till's items-sold export, matched by SKU, then
  barcode, then exact name with variation; rows added up per item and place; negative quantities are returns. Preview
  first; applying is one adjustment per line, so a line that can't apply (usually not enough on hand) is recorded and
  retried alone later. A live connector to one till system needs its developer account and a choice of which first.
* **Superseded by ADR-068** for the sales import: it's now a kind of import, through the same screens as any other.
* **Auto repair:** jobs carry a vehicle and VIN (shown when the business type works on vehicles, or once filled);
  items carry other part numbers (OEM, aftermarket, superseded) and search matches them and the vendor's number.
* **Also fixed:** an organization name with an underscore failed setup (its web address kept the underscore).
* **Not yet:** live till connectors (Square, Shopify, Lightspeed); core charges and returns; variants in the API and on
  labels; service time or client records for salons; special-order parts tied to a job's PO.
* Superseded by ADR-066 for folders: presets start with categories now.
* Superseded by ADR-064 for jobs: no Job record, starter jobs module, vehicle or VIN; Use stock takes an optional job reference.
* Superseded by ADR-071 for Pick an order: pick lists were removed, and warehouse crew have four buttons.

## ADR-035 The public demo site
* **Context.** Prospects should try the product as their kind of business: the example businesses (café, plumbing,
  salon, clothing) and Kestrel Steel. Shared logins on the real site would let any visitor change the password, see
  everyone's edits and send invitation email to real addresses.
* **Decision: a separate deployment** (`config/deploy.demo.yml`, `demo.magpieinventory.com`) with `DEMO_SITE=1`
  (`Demo.enabled?`), its own databases, and no Stripe or SMTP settings.
* **Sign-in is a business picker** (`Demo::BUSINESSES`): one tap per login (`DemoSessionsController`, a route that
  only exists in demo mode, signing in only those logins and opening that business). The home page opens it; sign-up,
  the sign-up link and password resets are gone. Every login shares `Demo::PASSWORD`, shown on the page.
* **Turned off** (`DemoSite#not_in_demo`, a message instead of an error): invitations, billing, API tokens and
  webhooks, member and ownership changes and deletion, support access, logos, profile photos, profile, password and
  email changes, two-step setup, account deletion, signing out other sessions. No email is sent
  (`perform_deliveries`). The support staff login isn't created. Everyday work and settings like roles, features and
  crew buttons stay on: trying them is the point.
* **Nightly rebuild** (`DemoResetJob`, 3am Eastern via `config/recurring.yml`; `bin/rails demo:reset`): delete stored
  files, truncate every table in one statement, run `db/seeds.rb`, build Kestrel Steel (`DEMO_KESTREL_ITEMS`, default
  30,000). It refuses without `DEMO_SITE=1`, and outside development on a database without "demo" in its name, so a
  misplaced switch can't empty the real site. A banner on every page says the logins are shared and reset nightly.
* **Rejected:** a private copy per visitor (offered; the owner chose shared logins); hiding the password behind the
  buttons only (people also sign in from the native apps, which need email and password).

## ADR-036 The public site, by kind of business
* **Context.** The signed-out site was one short page about counting; the product now also covers multi-site stock,
  ordering, frontline crew screens and six industries with demo businesses.
* **Pages:** a home page (what it does, the industries, everything else, bringing your data, a closing call) and one
  page per demo business (`/for/maintenance-stores`, `cafes-restaurants`, `plumbing-hvac-electrical`, `salons-spas`,
  `clothing-shoe-stores`, `tools-equipment`), on a `marketing` layout with an Industries menu, a mobile menu and a
  footer. The words live in one place (`Marketing`); the brand, colours and type are the app's own.
* **Screenshots are real.** `script/marketing_screenshots.rb` signs in as the demo logins on a running app and
  captures each screen at phone or desktop size into `app/assets/images/marketing` (WebP, about 1.6 MB for all 22);
  re-run it after UI changes. A test fails if a page names a screenshot that isn't there. Phone shots sit beside the
  words; desktop shots run full width so they can be read.
* **Only what exists.** Every claim describes a shipped feature. Left out until true: app store badges, pricing,
  hosting location, connectors that aren't built.
* **Signing up from a business's page** carries its business type into setup (`session[:signup_use_case]`).
  "Try the demo" links appear only when `DEMO_SITE_URL` is set, and open that business on the demo site's picker.
* **Search engines:** titles, descriptions, Open Graph images and canonical links on every public page,
  `/sitemap.xml`, and a `robots.txt` from the app that points at it, or says `Disallow: /` on the demo site.
* **Every feature** (`/features`, `Marketing::FEATURE_GROUPS`): the home page stays a short pitch; the full list, by
  area, is its own page, built from the shipped features and ADR-033 to ADR-036. Partial or
  planned work isn't listed.
* **Compared with Sortly and Trakr** (`/compare`, `Marketing::COMPARISON`): from dated research of their
  public websites and help centres, paraphrased. Each answer is yes, no, partly (with what's
  partial) or "not in their public documentation"; nothing is inferred. Rows where they're ahead are shown (app store
  apps, QuickBooks Online, label printing, RFID, scheduled reports, Slack and Teams, social sign-in). No pricing. The
  page says when each was checked, how to report a mistake, and that neither is affiliated. Re-check both before big
  launches and update the dates.
* **The footer** says "A product of Bunker41 Inc.", linked to bunker41.ca (`Brand.maker`, `BRAND_MAKER`; empty for a
  white-labelled deployment).

## ADR-037 A free beta, feedback, real legal pages and our own error tracking
* **Context.** To get users and testers, the app is free for a while. It already was in practice (one unlimited plan,
  billing off until Stripe keys exist); what was missing was saying so, hearing back, and terms that aren't placeholders.
* **The beta switch** (`BETA=1`, `Beta`): a strip across the top of every page ("Magpie is in beta. It's free for now,
  with at least 30 days' notice…", one short line on a phone, hideable for the browser session, not on `/beta` or the
  demo site), a "Beta" label beside the logo on the public site, sign-in pages and the app's sidebar ("About the beta"
  in More on phones), "Free during the beta" where people sign up, and `/beta` (what it
  means: free with every feature, at least `BETA_NOTICE_DAYS` (30) days' notice before anything costs money, data
  stays yours and exportable, expect changes, how to send feedback). `Billing.configured?` is false during the beta
  even if Stripe keys are set. Sign-up stays open.
* **Who joined during the beta:** each organization created with the switch on gets `beta_joined_at`, shown on Plan &
  billing; `bin/rails beta:organizations` prints them with their owners as CSV. Nothing is promised publicly for them
  until pricing is decided.
* **Send feedback** (`FeedbacksController`, `FeedbackMailer`): in the sidebar and More for everyone signed in (not only
  during the beta), emailed to `Brand.support_email` with the page, browser or app, device, organization and role;
  reply-to is the sender. Not stored. Only on-site return paths (`url_from`); 5 an hour per person; off on the demo
  site, which sends no email.
* **Terms and Privacy** replace the placeholders, written for a Canadian company (PIPEDA, the Privacy Commissioner,
  30-day responses) and checked against what the code does: what's collected (no analytics, no third-party requests,
  camera decoding on the device), retention (account anonymized at once, 14-day organization grace, 7-day exports,
  error reports, backups), support access, offline queueing, and a beta clause (free, notice before fees, no automatic
  charges, data kept, as-is). The company is `Brand.legal_entity`, now defaulting to the maker (Bunker41 Inc.); the
  footers still read "© Magpie · A product of Bunker41 Inc.". Facts that depend on the deployment are in
  `config/legal.yml` (`LEGAL_*`): jurisdiction (default Ontario), data location, backup retention (30 days) and the
  names of the hosting, storage and email providers. A lawyer should still review both before relying on them.
* **Error tracking:** `solid_errors` in the primary database (simpler than a fifth database), read at `/support/errors`
  by staff with two-factor sign-in (`StaffController`, like support access). Reports carry user and organization ids,
  never params; resolved reports over 90 days old are cleared daily (`ErrorReportCleanupJob`), as the policy says.
  Optional email per error with `SOLIDERRORS_SEND_EMAILS` and `SOLIDERRORS_EMAIL_TO`. Kept through the demo site's
  nightly reset.

## ADR-038 The public site, second pass
* **Context.** The first public site (ADR-036) said the right things but read as one long column of text and
  screenshots. The goal was a site that sells the product as well as the product deserves, without changing the
  brand or saying anything that isn't true.
* **Same brand.** Magpie black, box teal and cream, the logo and the system font, as before. What's new is in
  `application.css` under "The public site": display type sizes, an eyebrow label, a hero backdrop (a dot grid and a
  soft teal light), window frames with three dots, and `band`, which redefines the app's own colour tokens so cards,
  links and muted text work on a magpie-black section (deep teal in dark mode, with its own focus ring colour).
* **Home page:** a centred hero over the real dashboard and a count on a phone; plain facts under it (counts offline,
  14 business types, imports, an append-only record, WCAG 2.2 AA), never customer numbers; where stock goes wrong;
  a product tour in tabs (`tabs_controller`, the ARIA tabs pattern; without the script every panel shows); four
  steps to the first order; a dark band of frontline staff Homes from three demo businesses; the industries; the
  rest of the toolkit; security and data; switching; the beta (only while `BETA=1`); questions and answers; and a
  closing call on a dark band. No testimonials, logos, user counts or results: there aren't any yet.
* **Industry pages** open with their own real screens and show what that business type starts with, read from
  `Organizations::Presets`: its places, folders and the buttons on its frontline staff's Home, so the page can't
  drift from what sign-up actually creates.
* **Dark screenshots.** Signed-out visitors get the theme of their device, so every screenshot has a dark capture
  (`THEME=dark ruby script/marketing_screenshots.rb`, `name-dark.webp`) swapped in with `<picture>` and
  `prefers-color-scheme`; a signed-in visitor's chosen theme picks one directly. Both sets were captured from a
  server without `BETA=1`, so the beta label isn't in them. A test fails if a screenshot has no dark capture.
  44 files, about 3.5 MB.
* **Also:** `/features` gets a sticky menu of areas and cards per area, `/compare` a summary per competitor and
  jump links, sign-in and sign-up a panel beside the form on wide screens (not on the demo site or in the native
  apps), a fuller footer, and structured data for search engines (`SoftwareApplication` and `FAQPage`). No new
  external requests: no web fonts, scripts or trackers.

## ADR-039 Help becomes the guides
* **Context.** The help centre was 29 short articles (about 6,500 words) in a narrow column on the sign-in
  layout, with no pictures. People learning the product, and people choosing it, need documentation that covers
  every screen, in the spirit of the Ruby on Rails Guides: read in order or dip in, always know where you are.
* **Content.** One Markdown file per guide in `app/content/help`, as before, so support can edit without code.
  Front matter adds `chapter` (eleven chapters, `HelpArticle::CHAPTERS`, in reading order), `position` and `learn`
  (what a reader will know afterwards, shown at the top like the Rails Guides). Every guide was checked against the
  code, the thin ones were expanded, and new guides cover what had none (custom fields, units and packs, lots and
  serials, activity, count schedules, reordering, vendors, comments, organizations and your data, the API, devices).
  "Magpie" in a guide is replaced with `Brand.name` when it's read.
* **Renderer.** `SimpleMarkdown` stays deliberately small and escapes everything first. It now numbers `##` and
  `###` sections (1, 1.1) with ids built from the heading text and returns them as the table of contents. It also
  handles lists that follow their sentence, numbered steps, pipe tables, `> Tip:` / `> Note:` / `> Warning:`
  callouts and screenshots (`![alt](name "caption")`, names limited to lower-case words and hyphens). Links that start
  with `/` get the organization's prefix, so a guide read inside the app stays inside it.
* **Pages.** Signed out, help uses the public site's layout; inside an organization, the app's. A guide page has
  the guides by chapter in a sticky sidebar, the guide, and "On this page" with the section being read marked
  (`toc_controller`). The columns come and go with container queries (`@container`), so the same page fits beside
  the app's own sidebar and on a phone, where both lists fold into disclosures. Then previous and next, and a way to
  email support. The front page has search (every word must match; the title counts most; results show the
  matching sentence with the words marked), the first three guides as a path, and every chapter.
* **Screenshots** are real, captured by `script/help_screenshots.rb` from the demo businesses and Kestrel Steel,
  cropped to the part a guide is about, light and dark (`name-dark.webp`, swapped with `<picture>` like the public
  site's), from a server without `BETA=1`. Steps only open screens; nothing is saved. They open larger in a
  `<dialog>` (`lightbox_controller`), or as the image itself without JavaScript. Width and height are read from the
  WebP header so pages don't jump. Tests fail when a guide shows a screenshot that hasn't been captured in both
  themes, when one isn't used, or when a link points to a guide or section that doesn't exist. 43 guides (about
  58,000 words) and 106 screenshots: 212 files, about 12 MB. Three planned shots of the import screens were left out
  because capturing them means uploading a file, and the script never saves anything.

## ADR-040 What writing the guides turned up
* Superseded in part by ADR-069: the audit log is in Settings › Security & audit, no longer a report.
* **Context.** Checking every guide against the code (ADR-039) found places where the product didn't do what its
  own screens, the public site or the privacy policy said. Each was fixed in the product rather than documented as a
  limitation, and the guides now describe the fixed behaviour.
* **Audit log.** The public site, the privacy policy, the permission "View the audit log and user activity" and the
  support access screen all promised one, but there was no screen. `Reports::AuditLog` lists every `AuditEvent`
  (who, when, what, the record, what changed, IP address and device), filtered by dates, person and kind of record,
  with the report framework's downloads and saved views. Changes made during a support session say "(support)". Ids
  and nested values are left out of Details because they mean nothing to a reader.
* **Export everything follows the role.** No Cost column without "See costs and inventory value" (price shows in the
  app to everyone, so it stays), and someone kept to certain places gets only those places' stock, minimums,
  serials, places and history.
* **Labels need permission.** Item labels need the item permission and place labels the location one, as the
  permission names now say ("…and label items, and organize folders"; "Create, edit and label locations"; folders
  were always the item permission).
* **Same till file twice.** Sales imports keep a SHA-256 of the file. Lines an earlier applied import of the same
  file took off stock show "Already taken off" and are skipped, so fixing unmatched rows and uploading the file again
  (as the screen suggests) never counts a sale twice. A different file is a different sale.
* **Lot-tracked check-outs** were refused by the ledger. A check-out now records its lot (`checkouts.lot_id`),
  chosen first to expire first, and returns go back to it.
* **Menus.** Settings appears for anyone whose role has a settings section (importing, vendors, API, billing),
  opening on the first one; it was only for owners and admins, so managers couldn't reach Import. The use screen
  (with its kits) and Restock appear in the full app wherever the business type or one of its roles uses them.
* **Smaller ones.** Import numbers read "1,200" as twelve hundred (one comma before three digits is thousands; a
  decimal comma still works). A job's Return unused starts on the reason Returned, the one that comes off the job.
  Hints that named the wrong thing were corrected. The Kestrel seed no longer fails when its history starts on a
  Monday, or when parts drawn after a line was counted would leave a cycle count below zero.
* Superseded by ADR-066 for folders: the item permission now says "organize categories".
* Superseded by ADR-064 for the job page's Return unused: jobs were removed.

## ADR-041 Loose ends from the guides
* **Context.** Smaller gaps the same check found, left out of ADR-040 and fixed afterwards.
* **Draft pick lists** had no way out: the delete action existed but nothing reached it. A draft shows **Delete
  draft** (nothing is reserved, so there's nothing to cancel), audited as `pick_list.deleted`; lists that are ready
  or being picked are still cancelled.
* **Archived vendors** can be restored. Settings › Vendors lists them under Archived vendors, and their page says so;
  archiving and restoring are audited. The name stays taken while archived, so restoring is the way back.
* **Push alone** never notified: the notifier skipped anyone without In app or Email before reaching push. Push now
  creates the notification too (push sends it, and a tap opens it), once push is set up. Digests only include the
  kinds ticked for Email, so an In app or Push tick never turns into an email (the security notice to owners, already
  emailed by `SupportMailer`, no longer comes a second time in a digest).
* **Label size** is saved in `users.preferences["label_template"]` when labels are printed; the form already read it.
* **Refused count entries** stayed on the device until sign-out, behind a status pointing at a message the next scan
  replaced. The status now has **See why**, listing each refused entry (what, when, which count if another, and the
  reason) with **Clear these**. The review page lists them too, since after counting finishes a reload lands there.
  Entries refused for one count show on any count's screen: they're that person's, on that device.
* **Then eight more** from the same check:
  * **Time zone.** The zone in Your account now sets the clock for times on that person's screens in every
    organization (blank: the organization's, as the select always said). Business days stay on the organization's
    clock: crew "today", report exports, count PDFs and digests already read `organization.zone` directly.
    Times on screen carry no zone name, so the organization's clock is the default and a personal zone is a choice:
    sign-up no longer saves the device's zone as the person's (a migration clears those, none of them chosen), and
    the new-organization and sample forms send it instead, behind a zone picked in Your account.
  * **Scan shortcut.** The manifest pointed at `/?action=scan`, which nothing read. It now opens `/go/scan`, which
    goes to Scan in the last organization, through sign-in if needed (the location is stored).
  * **Hand scanners** do what the screen's own scan button does on **Scan an item** steps, Log waste, Use stock
    and receiving (`data-scan-mode`), instead of opening the item page. On receiving, a scan goes into the serial
    number box chosen last (clicked in, or its Scan button), or the only one, and otherwise says so: it never leaves
    the form. Hand scans carry no camera context, since the box chosen since then wins.
  * **New lots while counting.** A lot-tracked item without a single line to count on raises `Counts::LotNeeded`
    (web: 422 `lot_needed` with the item's lots; API: `error.code` `lot_needed`). The counting screen asks which
    lot it is, and lines have **Another lot here**. `lot_number` matches an existing lot in any case or makes a
    new one with `lot_expires_on`, expected 0. The lot record exists from then on; stock arrives at completion.
    The device no longer guesses the first of several lots at a place.
  * **Archived places** are listed under Archived places on Locations with Restore (managers); restoring is audited.
  * **Required checkboxes.** A checkbox always has an answer, so `required` is cleared for checkbox fields and the
    form doesn't offer it. The form also only shows Dropdown choices for a dropdown.
  * **Serial status.** `retired` covers every unit that isn't here, including one registered before it arrives, so
    it reads **Not in stock** (the stored value is unchanged, so the API and data don't move).
  * **Type hint** says what Type does (the icon and the item list filter); any item can be checked out.
* Superseded by ADR-071 for draft pick lists: pick lists were removed.

## ADR-042 Production on the shared droplet
* **Context.** Production was written for managed services: PostgreSQL with point-in-time recovery, a private S3
  bucket, and separate web and job hosts. Three other apps already run on one DigitalOcean droplet in Toronto
  (2 CPUs, 4 GB) behind a shared kamal-proxy, each with its own database as a Kamal accessory.
* **Decision.** Magpie deploys there with Kamal (`config/deploy.yml` and a `production` destination, `docs/DEPLOYMENT.md` §3):
  * One container: Solid Queue inside Puma, one Puma process, capped at 1200 MB so Magpie can't take the other apps'
    memory. A 2 GB swap file covers the moment during a deploy when the old and new containers both run.
  * PostgreSQL 18 as the `magpie-db` accessory on Magpie's own Docker network, with no published port; all four
    databases on it. Files on disk (`ACTIVE_STORAGE_SERVICE=local`), still served only through
    `AttachmentsController`.
  * The database, files and backups on an encrypted DigitalOcean volume, `magpie-data`. Nightly dumps and file
    snapshots stay 14 days on the droplet; the Mac pulls an age-encrypted copy each morning and keeps 30.
  * Secrets passed as environment variables from 1Password, never from the repository or whoever deploys'
    environment (ADR-043). Deploys come from `main` only.
  * Staging and the demo site refuse to run until they have their own service name, hosts and storage: a Kamal
    destination inherits production's accessories, whose names don't change with the destination.
* **Consequences.** No managed database or bucket to pay for, and one setup to look after for all four apps. Losing
  the droplet or its volume loses up to a day of changes, where point-in-time recovery would lose minutes; moving to
  a managed PostgreSQL and a bucket is a change to `config/deploy.yml` and the environment, which §2 still supports.
  Memory is the limit: the next app, or a busy Magpie, means a bigger droplet. The Terms and Privacy Policy state
  where data is (`LEGAL_*` in the production destination: Canada, DigitalOcean, Postmark).

## ADR-043 Open source under the AGPL
* **Context.** The code is to be published. Magpie's business is the hosted service: the people it's for want an app
  that works on their phones with backups and updates taken care of, not a server to run. Publishing is mostly about
  being found and trusted ("an open-source alternative to Sortly"), and costs the same under any license: competitors
  can read the code, its security has to hold up in public, and self-hosters will ask for help.
* **Options.** MIT; the O'Saasy License (MIT, except that no one else may offer it as a competing hosted service);
  the GPL; the AGPL.
* **Decision.** The GNU Affero General Public License, version 3 (`LICENSE`). Under the GPL a modified copy run as a
  hosted service never has to share its changes; the AGPL makes anyone who offers a changed copy over a network offer
  its source too. O'Saasy would also stop others from selling hosting, but it isn't open source, which loses the
  directories and the description that publishing is for; a reseller would still have to rename it (`TRADEMARKS.md`)
  and run it. Every version released under the AGPL stays under it, so this can't be taken back. Before publishing:
  * Secrets the standard Rails way: each deployment's own production credentials
    (`bin/rails credentials:edit --environment production`), opened by `RAILS_MASTER_KEY`, with environment
    variables of the same names winning. The repository ships none. magpieinventory.com passes its secrets as
    environment variables instead, since its credentials would otherwise have to be committed to the public
    repository, and uses new values, so the encrypted credentials in the earlier, unpublished history are never live.
  * `config/deploy.yml` is what any deployment shares. The server, domain, registry, SSH key and mail settings are a
    Kamal destination (`-d production`) kept out of the repository, with examples beside it.
  * Progress notes, the remaining-work list, competitor research and the reasoning behind ADR-024 stay private, as
    does the video studio, which also serves another product.
  * Every page with a footer, and Help, links to the source (`SOURCE_CODE_URL`, this repository by default), so a
    changed copy can meet section 13 by pointing it at its own.
  * Pull requests aren't accepted for now. When they are, contributors sign an agreement first, so the copyright stays
    with one holder: that keeps the native apps publishable in the app stores, whose terms conflict with the AGPL for
    code we don't own, and leaves room to offer a commercial license.
  * Other copies start without the public site (ADR-036) and open sign-up (`PublicSite`): a copy opens on sign-in,
    sign-up only until its first account, then invitations. magpieinventory.com sets `PUBLIC_SITE=1`. Leaving it
    out by default means a new copy doesn't present itself as Magpie's sales site or let strangers create accounts.
    Its Terms and Privacy Policy, which describe the hosted service, appear only with `LEGAL_PAGES=1`.
* **Consequences.** Anyone may run Magpie, including as a paid hosted service under another name, as long as they
  share their changes; the hosted service has to stay the easiest way to use it. Anyone can read how it works,
  tenancy and sign-in included, so its security rests on the code being right rather than unseen
  (`docs/SECURITY.md`; reports as `SECURITY.md` says). Self-hosters get `docs/DEPLOYMENT.md`, written for any server.
  Every Kamal command names its destination (`-d production`).

## ADR-044 Self-hosting with a prebuilt image and Docker Compose
* **Context.** Building from source and deploying with Kamal (`docs/DEPLOYMENT.md`) suits developers. Most people who
  want their own copy have a server or a spare computer and Docker, and want to answer a few questions.
* **Decision.** A version tag (`v1.2.3`) publishes the image to `ghcr.io/bunker41-inc/magpie-inventory` for Intel/AMD
  and ARM (`.github/workflows/release.yml`). `self-hosting/install.sh` asks how it's reached, who runs it and the mail
  settings, generates the secrets into `.env` (environment variables, so no credentials file or master key), takes
  `compose.yaml` and the backup script out of the image so they match its release, and starts three containers: the
  app, PostgreSQL 18 and the nightly backup from ADR-042. HTTPS comes from Thruster in the app's image
  (`TLS_DOMAIN`), so there's no proxy to run; a copy behind its own proxy, or on plain HTTP for a trial
  (`FORCE_SSL=false`), is the same files with different settings. The first account on a copy without the public
  site is confirmed without an email, since the copy may not have mail settings yet.
* **Consequences.** Updating is `docker compose pull && docker compose up -d`; the entrypoint migrates. The image is
  public once the repository is, so anything in the repository's tree is in it (`.dockerignore` keeps out docs,
  design files, native apps and deploy settings). Whoever reaches a new copy first creates its first account, so the
  script says to do it straight away. The compose setup is a second deployment path to keep working: the system has
  no test for it yet beyond running the script.

## ADR-045 Gitflow
* **Context.** With the code public and an image people install, what's released has to be distinguishable from
  work in progress: self-hosters update to `latest`, and magpieinventory.com deploys whatever is on `main`.
* **Decision.** Gitflow (`docs/RELEASING.md`). `develop` collects finished work from `feature/*` branches; a
  `release/x.y.z` branch from `develop` gets its changelog entry and is merged into `main`, tagged `vx.y.z` and merged
  back; `hotfix/x.y.z` branches from `main` fix a release. `main` only changes by those merges, so it is always the
  latest release: the tag publishes the image (ADR-044), and production deploys from `main` (the pre-build hook
  refuses anything else). Versions are SemVer. CI runs on `main`, `develop` and every pull request; Dependabot targets
  `develop`. Repository rulesets enforce it for everyone, maintainers included: `main` and `develop` change only
  through pull requests that pass CI (`main` only from `release/*` and `hotfix/*`, checked by `gitflow.yml`), and only
  admins create version tags.
* **Consequences.** A fix reaches production through a release or a hotfix, never by committing to `main`. Releases
  are small and frequent rather than batched, so `develop` doesn't drift far from what's running.

## ADR-046 A demo account on the real site
* **Context.** Apple and Google need a login to review the apps, and the store builds talk to magpieinventory.com, so
  the demo site (ADR-035), a separate deployment that isn't set up, can't serve them. People who want a look before
  signing up need one too. The owner chose `demo@example.com` / `demo123`, an account nobody can delete, protected
  from abuse, that starts over every night.
* **Decision: one shared login on the real site** (`Demo::Account`), on only with `DEMO_ACCOUNT=1` (magpieinventory.com's
  deploy settings), so other copies (ADR-043) never get a login with a published password. `users.demo` marks it.
  The sign-in page shows the email and password, with a button that signs in with them; a banner on every page says
  everyone shares it, it starts over at 3am Eastern, and not to enter anything real. The password is shorter than the
  12 characters everyone else needs (saved without validation): reviewers type it on a phone.
* **Turned off for it** (`not_in_demo`, with ADR-035's message reworded): everything ADR-035 turns off (password, email
  and profile changes, account deletion, two-step setup, signing out other devices, invitations, member and ownership
  changes, organization deletion, billing, support access, API tokens and webhooks, logos, profile photos, feedback),
  and also item photos and attachments, imports and sales imports (everyone would see the files and what they add),
  revoking tokens and webhooks (it would sign other visitors' apps out), new organizations, joining other people's
  organizations, renaming the organization (everyone sees the name), and changing roles (`not_in_demo_account`, as
  the demo site leaves them on): a custom role's name is text every visitor sees, and roles can be opened to see what
  they allow. Everyday work, settings and features stay on: trying them is the point.
* **What a shared login would otherwise break or expose:** wrong passwords never lock it (anyone could lock out the
  reviewers); nothing is emailed to it (`Demo::MailInterceptor`: example.com takes no mail, and bounces hurt the sending
  reputation); its visitors' IP addresses aren't kept on the account, its devices or the audit log, all of which every
  visitor can see; per-person rate limits (scans, device tokens) count per address instead; and each address is
  capped at 120 changes a minute and 1,500 an hour (429 for JSON), so a script can't flood it. Reading isn't capped.
* **Nightly rebuild** (`DemoResetJob`, 3am Eastern; `bin/rails demo:account` by hand, which also creates it): in one
  transaction, the account is put back as it started (its password only if it changed, since a new hash signs
  everyone out), its organization is deleted (`Organization#purge!`) and the café, Daybreak Coffee, is built again
  (`Demo::Cafe`, ADR-086; Demo Hardware Co with the sample workspace's 12 items before that), at the same address so
  open pages and the apps carry on. An organization a real person also belongs to is never deleted; the demo login just leaves it. A
  regular account at that address is never taken over: the rebuild refuses.
* **App review:** the review notes give this login and say it can't be deleted; reviewers can create their own account
  to try deleting one.
* **Rejected:** the demo site for reviewers (the apps would need another host); a copy per visitor (more to clean up,
  and the stores want one fixed login); limits by plan (`config/plans.yml`), which would show "Upgrade" messages.

## ADR-047 Counting offline in the apps, and in every view of a count
* **Context.** Offline counting (1.5.0) didn't work at all in the iOS and Android apps, and only partly in a browser
  or the installed web app:
  * iOS turns service workers on in an app's web view only for the app's *app-bound domains*, which Magpie didn't
    declare, so nothing was stored on an iPhone.
  * In the apps every tap is a Turbo fetch. When it failed, the app showed its "You're offline" screen; a browser
    instead loads the page in full, which the service worker answers.
  * A count was stored only at the addresses opened online. Offline, its other tabs, places, searches and pages (past
    100 lines) fell to the offline page, and reopening one showed quantities from when it was opened.
* **Decision.**
  * iOS declares `WKAppBoundDomains` (magpieinventory.com, www., localhost) and keeps its web views to them
    (`limitsNavigationsToAppBoundDomains`), which turns service workers on. Links to other hosts already open in
    Safari's view. Only when the server is one of them (`AppConfig.limitsToAppBoundDomains`), or a build pointed at a
    Mac's address would load nothing. Android's web view already runs service workers over HTTPS.
  * The service worker answers a Turbo fetch it can't send with the stored copy, or the offline page, just as it
    answers a full page load (not for prefetches). It keeps one copy per page, whatever the query string, and marks a
    copy it answers with as one (`data-offline-copy` on `<body>`).
  * Offline, the counting screen is drawn on the device (`renderOffline`, `lib/offline_count.js`): the view the
    address asks for, from the count's lines kept on the device (the snapshot, which now carries what each line
    shows) with the entries waiting to be sent on top, a page of 100 at a time with a button for more. Offline,
    tabs, places, searches and pages of the count are drawn in place instead of fetched (`turbo:before-visit`).
  * The snapshot follows what's counted: each answer from the server (saved at once) and rows replaced by live
    updates. A count reopened offline shows what was counted before the connection went.
  * The camera's barcode reader (zxing), which loads only when the camera opens, is fetched once on a count screen in
    browsers without a built-in reader, so a phone that never scanned online can scan offline.
* **Rejected:** rendering every line into the stored page (megabytes for a large count, and still one copy per view);
  storing each view's address as it's opened (only what was opened online works offline); Turbo's offline support
  (not released in Turbo 8).
* **Verified:** the system tests in a browser; the iOS app in the simulator with its server stopped (a service worker
  in the web view; a count's tabs and the offline page instead of the error screen, on a tap and on a cold start; a
  line counted offline sent once the server was back). Not yet on a phone or an Android device.

## ADR-048 Items and stock kept on the device
* **Context.** The owner wants every critical part of Magpie to work with no connection, in a browser, the installed
  web app and the native apps: a crew member in a walk-in freezer keeps counting, moving stock and adding or editing
  items. Screens are drawn on the server (Hotwire), so offline needs the data on the device and screens drawn from it.
  The owner chose the order: items on the device (this), then moves, restock, waste and use, then adding and editing
  items, then deliveries, pick lists and check-outs. Billing, settings, invitations, reports, imports and approvals
  stay online.
* **Decision: each device keeps the items, places, folders and stock its person works with** (`Offline::Catalog`,
  `GET /o/<org>/offline/catalog`, `lib/offline_store.js` in IndexedDB), a page of 1,000 at a time, then only what
  changed. Which items: all of them up to 5,000 in the business (the owner's choice); past that, the ones stocked at
  the places the person works (all places for someone not limited to some). Each kind of record has its own position,
  (updated_at, id), so no page skips rows sharing a timestamp; once caught up, positions step back 5 seconds for rows
  committed late. Archived and deleted records arrive as tombstones. When what someone keeps changes, the device starts
  again. A barcode or pack change now touches its item, so devices and the API changes feed hear of it.
* **When it syncs** (`offline_sync_controller.js`, in every organization page): on opening a page, at most once a
  minute; on reconnecting; when asked after a change made here. Then the service worker is asked to keep the items list
  and an item's page ("warm"), so they open offline even if nobody opened them online.
* **Screens drawn offline** (`offline_view_controller.js`, `lib/offline_items.js`): the items list (search, including
  by barcode, folder, place and stock filters, 100 at a time) and any item's page (on hand, where it is, details). The
  item page is kept once for every item (`X-Offline-Shell`, stored as `/o/<org>/items/:id`) and hidden until drawn for
  the item asked for. Photos, history and approvals need the connection, and say so. The offline page links to each
  organization's items as well as to stored counts.
* **Signing out wipes all of it**, the count snapshots too (before, only the outbox was wiped).
* **Rejected:** keeping each item page as it's opened (only items opened online would work); the API's sync feed with
  a device token (the web uses the session, and the native apps run this same web code); a separate offline app (two
  versions of every screen to keep in step).
* Superseded by ADR-066 for folders: devices keep categories (the store's version 3 fetches everything again).

## ADR-049 Moving, using and writing off stock offline
* **Context.** Phase 3 of offline everywhere (ADR-048): a crew member with no signal moves stock, logs waste, uses
  stock on a job, updates a quantity and restocks a van, and it all reaches Magpie once the connection is back.
* **Decision: the stock screens are drawn from what the device keeps** (`lib/offline_stock.js`) when they open with no
  connection or the connection goes: Move (`/transfers/new`), Update stock (`/adjustments/new`), the write-off screen
  (`/waste`), Use (`/use`) and Restock (`/restock`). A controller marks a screen with `offline_screen!` (kind, plus
  what the device doesn't have: the places this person may use, reasons, open jobs), the layout wraps its content for
  `offline_view_controller.js`, and the service worker keeps each one ahead of time. An item is chosen by searching
  what the device keeps or by scanning (the scanner's "choose" mode: one code, no server).
* **Each change is queued on the device** (`lib/offline_changes.js`, an outbox of its own) and handed to the native
  app's queue too, with one id, then sent to `POST /o/<org>/offline/mutations`, which runs the native apps'
  `Sync::Mutations` with the session: same operations, idempotency, outcomes and replays. The sync now takes the lot
  (`lot_id`, or a new `lot_number` with its expiry) and the job (`job_id`), and records the job on the transaction
  (the native queue never had it). `offline_changes_controller.js`, in every page, sends what waits when a page opens,
  when the device comes back online, right after a change, and every 15 seconds.
* **What the device shows counts the changes still waiting** (`applyPending`, read with the device's stock), so after
  a move both places show it. The device still checks what it can: enough stock there as far as it knows, a lot for
  lot-tracked items, a note for "Set to", which also carries the quantity the device saw so the server refuses it if
  stock moved meanwhile (ADR-019). Approvals, negative stock and the rest are checked by the server, as online.
* **What the server refuses stays visible**: a line under the offline banner counts what's waiting and what couldn't
  be applied, linking to "Waiting to send" (`/offline/changes`, drawn on the device), which lists both, with the
  server's reason, until the person clears them. Count entries waiting are listed there too.
* **Restock** works from places' minimums, now part of what the device keeps (a removed one arrives as a tombstone),
  with the same arithmetic as online.
* **Not offline:** serial-numbered items (which units is chosen from the server's list) and kits on Use.
* **Rejected:** replaying each screen's own form when back online (each would need its own error handling, and a
  failed replay would have no form to show it on); sending straight to the API with a device token (the web uses the
  session; the native queue already does that).
* Superseded by ADR-064 for `job_id`: offline use sends an optional `job_reference`; a `job_id` from an old queue is ignored.

## ADR-050 Adding and editing items offline
* **Context.** Phase 4 of offline everywhere (ADR-048): a crew member with no signal adds a product they've just
  received, or fixes one's name, SKU, barcode or minimum. The owner chose how edits that clash are handled: changes to
  different fields are all kept; a field someone else changed meanwhile keeps their value, and the offline edit is
  listed as couldn't be applied, with what was typed, never lost silently.
* **Decision: two more offline operations**, sent like the others (ADR-049) and by the native queue alike:
  * `item.create` runs `Items::Create`, as adding an item online does: name, SKU, description, folder, unit, minimum
    and reorder quantity, barcodes, and starting stock at a place (which follows the approval rules). Until it reaches
    the server, the item is "new:<the operation's id>" on the device, and moves, uses or edits of it carry that, so a
    product added in the freezer can be moved before there's signal. The server finds it from the stored outcome of
    that operation.
  * `item.update` carries the fields changed and the values the device saw before (`base`). Each field is applied
    unless the server's value differs from what the device saw and from what was typed; those are left as they are
    and returned as clashes (applied with `data.clashes` and a message, so the native queues need no new status).
    Barcodes are added and removed one by one; one already on another item is a clash too. Both need `items.manage`.
* **Screens:** Add item (`/items/new`) and Edit item (`/items/:id/edit`, kept once for every item) are drawn from what
  the device keeps when there's no connection (`lib/offline_item_form.js`): the fields above, a barcode by typing or
  scanning, and for a new item the unit and starting stock. An item added or edited here shows on the device straight
  away, marked "Waiting to send"; one added here has its page at `/items/0?pending=<id>`.
* **When an edit clashes**, the fields nobody else touched are applied, and the edit is listed under "Waiting to
  send" as couldn't be applied: "Left as someone else changed it: Name (you entered …, it's …)", until cleared.
* **Not offline:** photos and files, custom fields, packs, lots and serial settings, units of an existing item,
  archiving.
* **Rejected:** last write wins (one person quietly undoes another's change); refusing a whole edit for one clashing
  field (loses what didn't clash); giving offline items server ids ahead of time (the server would hand out ranges).
* Superseded by ADR-066 for folders: an offline edit changes the category.

## ADR-051 Checking deliveries in offline
* **Context.** Phase 5 of offline everywhere (ADR-048) covers deliveries, pick lists and check-outs, one at a time.
  First deliveries: the crew's Delivery arrived screen and checking an order in, where the delivery is unloaded,
  often a back door or a walk-in with no signal.
* **Decision: the receiving screen itself works offline.** Unlike the stock screens (ADR-049), it already holds all it
  needs, the order's lines and what's still expected, and each order has its own address, so the page is kept as it
  is: Deliveries (`/deliveries`) and the receiving screen of each order on its way, which Deliveries asks the service
  worker to keep (`offline_warm_controller.js`). Submitted with no connection, the form is queued instead
  (`offline_form_controller.js`, a generic form-to-operation step: each operation type turns the form's fields into
  its payload) and sent like any other change.
* **`purchase_order.receive`** runs `Purchasing::Receive`, as the receiving screen does: quantities per line, lot
  numbers and expiries, serial numbers, notes, and closing the order short for someone who may. Receiving more than
  was ordered (where that's not allowed), or an order closed meanwhile, comes back as a conflict for a person, listed
  on *Waiting to send*. The receipt counts in what the device shows until it's sent.
* **Not yet:** the receiving screen of an order not on the Deliveries list (open it once with a connection), and the
  quantities still expected aren't reduced on the device by a receipt waiting to be sent.

## ADR-052 Picking offline
* **Context.** Phase 5b of offline everywhere (ADR-048, after deliveries in ADR-051): picking a pick list in a
  warehouse aisle or a van with no signal, and completing it.
* **Decision: the pick list page works offline, as the receiving screen does.** Pick lists and each open list are
  kept on the device (Pick lists asks the service worker to keep the open ones). With no connection, a pick (typed,
  − and +, or "picked all") or a lot chosen is queued as `pick.record` and shown at once; a scan finds its line from
  the items the device keeps (ADR-048). The picked quantities the server last confirmed are kept on the device too, so
  the list opens offline as it was left, with what's waiting on top. Completing the list is queued behind the picks
  (`pick_list.complete`, through `offline_form_controller.js`, asking first as online).
* **The server applies them as the picking screen does** (`Picking::Workflow.pick!`, `choose_lot!`, `complete!`),
  in the order they were made: picking more than was asked, or a list completed or cancelled meanwhile, comes back as a
  conflict on *Waiting to send*.
* **Not offline:** picking serial-numbered items (which units is chosen from the server's list), creating or editing
  pick lists, cancelling one.
* Superseded by ADR-071: pick lists were removed; a pick queued on a device before then comes back rejected.

## ADR-053 Checking things out and in offline
* **Context.** The last of phase 5 (ADR-051, ADR-052): lending tools and equipment to people or jobs, and taking them
  back, on a site or in a yard with no signal.
* **Decision.** Checking out is drawn from what the device keeps, like the stock screens (ADR-049): the item by search
  or scan, who it's going to (a team member, a contact, someone new by name) or which job, where from, the lot, how
  many, when it's due, its condition. The screen's config carries the people, members, jobs and due date the device
  doesn't keep. Checking in uses the kept check-in page with the generic offline form step (ADR-051): the check-outs
  list keeps each open one and its check-in page on the device.
* **`checkout.create`** runs `Checkouts::CheckOut` and **`checkout.return`** runs `Checkouts::CheckIn`, as the screens
  do. Someone new is added only if the check-out goes through (one transaction). Both count in what the device shows
  until they're sent: out of the place lent from, back into the place returned to (not when it's lost).
* **Not offline:** serial-numbered items (which unit is chosen from the server's list), and adding contacts on their
  own.
* **That completes offline everywhere** (ADR-047 to ADR-053): counting, items (looking up, adding, editing), moves,
  stock updates, waste, use, restocking, deliveries, picking and check-outs work with no connection, in a browser, the
  installed web app and the native apps. Settings, billing, invitations, reports, imports and approvals stay online,
  as the owner chose.
* Superseded by ADR-064 for jobs: check-outs go to a person only.

## ADR-054 A weak signal shows the device's copy
* **Context.** Pages were network-first with no time limit. No signal fails at once and the device's copy shows, but
  a weak one (one bar at a walk-in freezer's door, crowded café Wi-Fi) can leave a request hanging for half a minute
  or more before it fails, with the screen stuck on the last page. That's the case the offline work was for, and it
  affects the installed web app and the native apps alike: both go through the service worker.
* **Decision.** The service worker gives the server 3 seconds (`SLOW_NETWORK_MS`). If it hasn't answered by then and
  the device keeps a copy of the page (its own, or its kind's), the copy is shown, marked as one, so the screen draws
  from what the device keeps, the banner shows, and what's recorded waits on the device, as offline. The server's
  answer still updates the stored copy when it arrives. A page the device doesn't keep goes on waiting for the server:
  showing the offline page instead would turn a slow page into a missing one.
* **Turbo's prefetch** (a link fetched ahead of a tap) gets the same limit, because a tap reuses it and would wait on
  it. One that fails is still not answered from the device (ADR-048). Taps on a phone don't reuse one: Turbo waits
  100 ms after the pointer arrives before fetching, and a tap clicks sooner.
* **3 seconds** is five times production's 99th percentile (under 600 ms for all pages over three days in December
  2026), so a healthy server doesn't trip it, and short enough that a crew member isn't left staring at the screen.

## ADR-055 The iPhone app is version 2 of Magpie's existing App Store listing
* **Context.** Before this app, Magpie was a separate iPhone and iPad app that kept each person's data on the device
  and in their own iCloud, with no accounts and no server. It's on the App Store as "Magpie: Inventory & Stock"
  (bundle id `com.simpleworks.beans`, last version 1.4.5, build 28). The store app built from this repository hadn't
  been submitted yet and was set up as a new listing (`ca.bunker41.magpieinventory`). App names are unique on the App
  Store, so a new listing couldn't use Magpie's name while the old one exists.
* **Decision: ship this app as version 2.0.0 of the existing listing.** It takes the bundle id
  `com.simpleworks.beans` (background sync task `com.simpleworks.beans.sync`, the offline queue's keychain service and
  log subsystem to match), and its version and build start above 1.x's (2.0.0, build 29). The listing keeps its name,
  and people who have 1.x get 2.0 as an ordinary update. It's signed by the same team as 1.x, so no app transfer.
* **1.x's data isn't carried over.** The owner chose to go straight to 2.0 rather than ship a last 1.x with an export.
  2.0 doesn't touch what 1.x left behind: its database stays in the app's container and in each person's iCloud, so an
  importer could still be written if someone asks. Nothing 2.0 stores (Keychain service, Application Support file) has
  a name 1.x used.
* **Follows from it:** the app keeps iPad (1.x supported it, and an update can't drop a device family); the App ID
  keeps 1.x's iCloud, App Groups and push capabilities, unused, and needs Associated Domains turned on; 1.x's
  subscriptions come off sale before 2.0 is released; production's `APPLE_APP_IDS` names `<TEAMID>.com.simpleworks.beans`
  so Universal Links verify. The Android app has its own package, `ca.bunker41.magpie` (`ca.bunker41.magpieinventory`
  until 2026-12-09, never published): Google Play has no old listing.
* **Rejected:** a new listing (needs another name, and 1.x's people would never hear of 2.0); a last 1.x release with
  an export in this app's import format (owner's call: not worth a release for 1.x's use).

## ADR-056 Design direction D: cool grey and teal, task first, everywhere
* **Context.** In December 2026 a competitor's rewritten app turned out to look almost identical to Magpie's, whose
  look (cream pages, warm greys, teal) every platform shares: the web screens are the apps' screens. The owner
  compared four directions and chose D: white cards on a cool grey page with Magpie teal as the one accent, a
  task-first Home, a tally counter for counting, the magpie as a character, a stock-health ring, and a Live Activity
  with widgets on iPhone. Asked whether that needs a native rewrite, the owner chose to build it into this app, so
  the web, the installed web app and both native apps change together.
* **Decision.** The design tokens in `app/assets/tailwind/application.css` move to D's palette: light `--canvas`
  `#f2f4f7`, `--surface` `#ffffff`, `--ink` `#0e1116`, `--accent` `#00675e`; a "Night Shift" dark theme of cool
  blue-blacks with mint `#3ddbc3` as the accent fill. **No cream, paper or beige backgrounds**, anywhere: pages,
  emails, launch screens, the browser bar. The app icon keeps its artwork on a white tile (owner's call), and
  `bin/rails brand:assets` renders every icon and launch image from it. Headings and big numbers use
  `--font-display` (`ui-rounded`: SF Pro Rounded on Apple devices, the system font elsewhere), so ADR-038's "no web
  fonts" holds. Radii grow (cards 20 px) and large buttons are 56 px tall. The logo's own colours don't change.
* **Follows from it:** every token pair was re-checked for WCAG AA (4.5:1 text, 3:1 fields, accent and focus) in
  both themes, and the axe-core crawls stay the gate; screenshots on the public site, in help and in the stores are
  re-captured; the native apps' launch colours, tint and icon change with their next build. The Home, counting,
  magpie and widget parts of D follow in their own changes.
* **Rejected:** a native SwiftUI rewrite to get the new look (months of work, iPhone only, and the web would keep the
  look-alike); D for the iPhone app only (two looks for the same screens).

## ADR-057 Counting one item at a time, and finishing a count offline
* **Context.** Design D (ADR-056) counts with a tally: one item on screen, a big +1, then the next. Counting already
  worked offline (ADR-047), but "Done counting" refused until every entry had been sent, so a count finished in a
  basement waited for a signal. The owner approved finishing offline on 2026-12-06.
* **Decision.** The count screen has two ways to count: **one at a time** (the default on touch screens, which
  remember a switch to the list) and the **list** (where a computer with a mouse or trackpad always opens, as the
  owner asked). One at a time is drawn on the device from the count's
  lines (the snapshot plus what's waiting to be sent), online and offline alike, from one template
  (`stock_counts/_tally`), so there's no second copy of the markup. Each tap is an ordinary entry with its own id, as
  the list's − and + are; a pack chosen on screen is kept on the entry ("1 box"). **Finishing offline** is a new
  offline operation, `count.submit` (Sync::Mutations), queued in the count's outbox *after* its entries and handed to
  the native app's queue as well. `Counts::Workflow.submit!` answers a count that's already finished as done, and
  `Counts::RecordEntry` answers an entry it already has before checking that counting is open, so whichever queue
  sends first, nothing is refused or recorded twice. A cancelled count is a conflict the person sees. After "Done
  counting" comes a finish screen: what this person counted and how long it took, and the differences in plain
  words only for those who may see expected quantities (blind counts hide them from counters); approvers go on to
  review from there.
* **Rejected:** one-at-a-time as a separate page (two screens to keep offline); sending taps as one entry per item
  when the person moves on (a lost phone would lose a half-counted shelf); finishing offline through the web app's
  separate change outbox (it could reach the server before the count's entries).

## ADR-058 Tactile pieces where hands are busy (direction E) on D's calm screens
* **Context.** After D (ADR-056) the owner asked for the playful, physical feel of Not Boring's apps. A fifth direction,
  E "Shiny" (magpies collect shiny things), drew it from things in a stockroom instead of copying anyone's look: a
  hand tally clicker, a label maker, a receipt printer, a scan trigger, an analog gauge. Made everywhere, it would make
  lists, settings and reports slower to read. The owner chose D's calm screens plus E's pieces where hands are busy.
* **Decision.** Counting one at a time is a **tally clicker**: a chrome plunger for +1 that presses in, a window of
  digit wheels that each roll to their digit, a knob for −1, a ribbed thumbwheel that drags one at a time (with keys
  for ten at a time), and a slide switch for each or a pack; the body is brushed steel in light mode and graphite in
  dark (`--device-*` tokens). It reads top to bottom: the number first, then the switch and thumbwheel, then −1, the
  plunger and a keyboard key at the bottom, where a thumb rests, so a hand never covers the number. Tapping the number
  types it too. On a phone the counter is scrolled to the top of the screen so the number, the plunger and Next fit
  above the tab bar. A drag is sent as one entry when it's let go. An optional **click** (made on the spot with Web
  Audio, no file) is off until turned on, with its switch beside One at a time and List, and remembered on the
  device; the haptic stays on. The same clicker, one line at a time, is on **receiving** a delivery and **picking**
  (`shared/_counter` with `counter_controller.js`, `shared/_walk_panel` with `walk_controller.js`; phones start there,
  List shows the whole list): what's clicked goes into the receipt's boxes, sent with the form as before, or is
  recorded as a pick (added, so quick presses can't land out of order), and picking stops at what's requested. A good
  scan with the scanner open stamps "Scanned" on the picture for a moment. The finish screen is a **printed receipt** with a stamp (white paper in both themes, as paper is).
  The magpie's gist is printed on **label-maker tape** above its sentence. In the browser and the installed web app
  the tab bar's **scan trigger** is a chrome ring around a teal button, and the viewfinder has teal corner brackets and
  a laser line; the native apps keep their own scanner and tab bar. Everything else stays as D drew it. Reduce Motion
  stops the rolls, presses and laser; the number is read out once tapping stops.
* **Rejected:** E on every screen (dense screens get harder to read and slower to scan); a 3D rendering engine (a
  native rewrite, ADR-056); sound on by default (back rooms and shared spaces); the name "Not Boring", another
  company's brand; a label preview drawn as label-maker tape (labels print on sheets, and the preview shows what
  prints).
* Superseded by ADR-071 for picking: pick lists were removed, so one line at a time is on receiving only.
* Amended 2026-12-12: every button on the clicker shows its press. CSS `:active` alone left most taps unseen
  (iPhone Safari and the apps' web views often skip it, and a quick tap ended before a press had shown), so
  `lib/press.js` marks a button pressed while a finger, mouse or key is down and holds it at least 110 ms. The plunger
  and knobs sink and darken, a grey key flashes teal, and SCAN and the each-or-pack switch press too; it goes down
  fast and comes back up a little slower. −1 and −10 are faded and stay up at zero (`aria-disabled`, so they keep
  their place in the tab order).

## ADR-059 iPhone widgets read a snapshot the app keeps
* **Context.** Direction D's plan gave the iPhone app widgets for stock health, changes waiting to send and what's
  running low, on the Home Screen and the Lock Screen. The owner confirmed the App Group from Magpie 1.x's App ID,
  `group.com.simpleworks.beans`. A widget extension is a separate process that can't use the web view's session.
* **Decision.** `GET /api/v1/summary` (scope `read`, which the app's device token has) returns stock health counted
  as Home counts it (`Items::Health`, with minimums at the places the person can see) and up to five items out of
  stock or low, out first. The app fetches it with its device token when it opens (at most every two minutes),
  after a background refresh and once a token is set up, and writes a small snapshot (`Shared/WidgetSnapshot.swift`)
  into the App Group's container; the count of changes waiting comes from the offline queue on every change.
  Signing out wipes the snapshot, so the next person on the phone doesn't see the last one's stock. The widgets
  only read it: no network and no Keychain in the extension, and a timeline that waits for the app to ask WidgetKit
  to draw again. Three widgets: **Stock health** (Home Screen small, Lock Screen gauge, line and inline), **Waiting
  to send** (small, gauge, inline) and **Running low** (medium, Lock Screen line); a tap opens Home or the items
  that are low. The group is a build setting (`APP_GROUP_IDENTIFIER`), so a copy signed for another team changes
  one line.
* **Rejected:** widgets fetching for themselves (the token in a shared Keychain, and a second client to keep
  right); configurable widgets (choosing a place or folder), for later; Android widgets, for later.

---

## ADR-060 Home says what needs you; everything else has its own page
* **Context.** A review of every page (2026-12-07) found Home had become a dashboard of everything: job buttons and
  chips, a magpie line, the stock-health ring, four number tiles repeating the ring's low and out counts, a Counting
  card (counts under way, the last count, accuracy, freshness, the next schedule), Needs attention, Recent activity,
  Favorites and Recently viewed. Counting had five ways in. Meanwhile nothing said when work had gone stale: a count
  left at 0 for weeks, late deliveries and overdue pick lists looked like everything else, and approval notifications
  stayed unread after someone had approved.
* **Decision.** Home is the job buttons (Count starts or carries on, so the header has no Start a count; Find is
  Search), then **Needs you** (`Dashboard::NeedsYou`): counts to review, counts open a week or more or past due, stock
  changes and orders waiting for approval, late deliveries, overdue check-outs and pick lists, and how many items are
  low or out, each with how long it has waited, the magpie saying how many. Beside it, the stock-health ring with Items
  and inventory value. How counting is going moves to **Counts**; activity stays on **Activity**; favorites become a
  filter on **Items** and, with recently viewed, the empty state of **Search**. Lists mark what's late (orders, pick
  lists, deliveries) and counts left open; purchase orders gain a **Late** filter. "Done counting" is a quiet button
  until everything is counted. When someone approves, rejects or cancels, everyone's approval notification for it is
  marked read. Crew Home: the Count button stands out only when there's something to count, an old count says when it
  started, and expired lots are "use or throw out first".
* **Consequences.** Home answers "what do I need to do, and what's waiting on me" in one screen. Freshness and accuracy
  are one tap further, on the page about counting. Favorites need Filter › Only my favorites (or Search).
* Superseded by ADR-071 for overdue pick lists: pick lists were removed.

## ADR-061 On iPad, the app's tabs are a sidebar when there's room
* **Context.** On iPad (iOS 18 and later) a tab bar controller draws its tabs as a floating bar along the top. The web
  pages hide their own sidebar inside the apps (the native tabs replace it), so an iPad in landscape had no side
  navigation, only the phone-style tabs at the top.
* **Decision.** The iPhone app turns on the tab bar controller's sidebar style on iPad (`mode = .tabSidebar`,
  `IPadSidebar`): the same five tabs (Home, Items, Scan, Counts, More) show as a sidebar when the window is at least
  1,000 points wide (landscape, or a large iPad at full width) and as the floating bar when it's narrower (portrait,
  Split View, Slide Over), set again on every rotation or resize. People can open or close it themselves. The tabs
  are fixed, so the sidebar has no Edit button. iPhone, and iPad on iOS 17, are unchanged.
* **Consequences.** Everything that isn't a tab is still under More, as on a phone. Listing every destination in the
  sidebar would need the server to send the person's navigation (it depends on role and features).

## ADR-062 Show each business what it uses
* Superseded in part by ADR-069: Reports is six reports plus the module ones; nothing is folded under More reports.
* **Context.** The full UI review (ADR-060) found the product spread wider than the promise: 16 reports on one page,
  12 settings tabs in a flat strip that ran off a phone's screen, all 44 help guides for everyone (crew saw the Sortly
  and Trakr migration guides first), till sales imports and sizes and colours offered to a heavy-diesel parts room,
  salon examples on its kits, and Open source and What's new in the public site's buyer menu.
* **Decision.** Nothing is removed; each business sees what it uses. Reports lists six first (inventory summary, low
  stock, count accuracy, movements, usage and dead stock, the audit log), the purchase order, check-out and job reports
  only when those modules are on, and the rest under More reports. Settings is four groups (Organization, Team, Items,
  Data), a section menu on phones. Help guides can name the modules they're about (`features`) and their readers
  (`audience: managers`): inside an organization a guide shows only when one of its modules is on, and the crew screens
  get the frontline chapter first without the managers' guides. Till sales imports and sizes and colours are offered
  where the business type sells over a counter, or once used. Kits give examples in the business's words. Archived
  items is for people who manage items. The public site leads with "your first count is your setup", and Open source
  and What's new move to the footer (with the badge by the logo).
* **Consequences.** A pilot team sees a smaller product shaped like their business. Anything hidden is still a link or a
  setting away, so nothing has to be rebuilt if a team needs it.
* Superseded by ADR-064 for the job report: jobs were removed.


## ADR-063 Bluetooth label printing: the page builds the bytes, the app delivers them
* **Context.** Trakr prints from its phone app to a Phomemo M110 over Bluetooth (COMPETITOR_TRAKR.md); Magpie only made
  PDFs. Phomemo has no public SDK, but its M110/M120/M220 commands are documented by projects that recorded its app's
  Bluetooth traffic (pyphomemo, MIT; phomemo-tools, GPL): ESC/POS-style speed, darkness and paper type, a `GS v 0`
  raster image at 8 dots per mm on a 384-dot head, and a feed, sent to characteristic `FF02` of service `FF00` in small
  pieces with pauses. Browsers can't reach Bluetooth on iPhone (no Web Bluetooth in WebKit), and the apps' web views
  can't either. In the app, loading a PDF into the web view also left the page behind it stuck.
* **Decision.** The iPhone and iPad app first. The server returns each label as data (`Labels::Drawing`: QR modules or
  Code 128 bars, the name and details, the size in mm); the page draws it at the printer's resolution with the same
  layout as the PDF (`lib/label_raster.js`) and builds the commands (`lib/printers/phomemo.js`, our own code from the
  documented bytes). A `label-printer` bridge component delivers them over CoreBluetooth (`BluetoothLabelPrinter`):
  it scans and asks once which printer to use, remembers it, and keeps the pauses. The same component shows the PDF
  in QuickLook instead of the web view. Two common M110 roll sizes (40 × 30, 50 × 30 mm) are added. On phones, Items
  gets Select, so several items can be labelled.
* **Consequences.** The printer logic is JavaScript, so Chrome on Android and computers (Web Bluetooth) and the Android
  app can reuse it with a different transport. The protocol isn't official: each model needs a real printer to try.
  Debug builds now add their dev server to the app-bound domains (`MAGPIE_DEV_HOST`), or a build pointed at a Mac on
  the local network spins forever.

## ADR-064 Jobs removed; a job reference instead
* **Context.** The 2026-12-08 product simplification review (owner-approved; no clients yet, so no data, saved views,
  labels or integrations to protect) found Jobs a second product inside the first: a list of jobs with statuses,
  dates, clients, vehicles and VINs, reservations, check-outs to a job and job cost, all to answer "what went on this
  job?". Trades and auto repair staff already have a work order or RO number from the system they bill from.
* **Decision.** Remove the Job model and `jobs` table, its pages, reservations, report, module (Settings › Features),
  permission (`jobs.manage`), job numbers and the vehicle and VIN, and `job_id` on `stock_transactions`, `checkouts`,
  `pick_lists`, `reservations` and `adjustment_requests`. Add an optional free-text `job_reference` (60 characters) on
  `stock_transactions`, `adjustment_requests` (kept through approval) and `pick_lists` (posted with the completed list),
  entered on Use stock, its kits, offline use and Update stock, and shown where the business type uses stock on jobs
  (`Organization#job_references?`: trades, construction, auto repair, facilities), where the organization has
  recorded any (a partial index answers that), or one is already there. The ledger
  tidies it, refuses more than 60 characters and counts it in the request fingerprint. The API takes it on adjustments
  and returns it on transactions, webhooks and approval requests. The Usage report has a row per item, place and job
  reference and a filter matching part of one. Check-outs go to a person (`person_id NOT NULL`; the migration moves a
  check-out to a job alone to a contact with the job's name), and reservations belong to a pick list (`pick_list_id NOT
  NULL`). The ledger is append-only, so `job_id` is dropped, not cleared, and old transactions keep no reference.
  Offline, a `job_id` from a change queued before the upgrade is ignored. Audit events about jobs stay; they name a
  record that's gone.
* **Consequences.** No job cost or per-job totals: the Usage report filtered by a reference is the answer, in units
  (with value on hand), not cost. Jobs can't be planned or have stock set aside ahead; a pick list made ready does
  that. The reference is free text, so "RO 4512" and "RO-4512" are two jobs. Job sites stay as a kind of location.
* Superseded by ADR-071 for pick lists and reservations: both were removed, with the pick list's job reference.

## ADR-065 No comments or @mentions
* **Context.** The 2026-12-08 product simplification review (owner-approved, no clients yet) asked what earns its
  place. Comments with @mentions sat on items, counts, purchase orders, pick lists and jobs: a second place for notes,
  with its own table, notification kind, setting and help guide. Nothing depended on them. Count completion and
  recount notes, reasons for sending an order back, stock change notes, shortage reasons and an order's notes each
  have their own field.
* **Decision.** Remove them outright: the `comments` table, its controller and route, the thread on each page, @mention
  matching and highlighting, the "Mentions and comments" notification kind and its setting, the help guide and the
  public site's line. The migration also deletes mention notifications already sent and the saved setting for them;
  rolling it back brings the table back empty. Items keep their description and notes.
* **Consequences.** One less thing to learn, test and explain. Conversation about the work happens outside Magpie;
  what must stay with a record goes in its notes or reason. A sent order's internal notes stay editable (Add a note /
  Edit notes), so news about a delivery goes there.

## ADR-066 One nested grouping for items: categories
* **Context.** Items had folders (nested, for finding things) and categories (a flat list, for reports and counts), plus
  tags. The two looked alike, a help guide spent a page telling them apart, and every form, filter, import, export and
  report had both. From the 2026-12-08 product simplification review, approved by the owner. There are no clients yet,
  so there are no saved views, labels or integrations to keep.
* **Decision.** One nested grouping, called categories, so the code and the screens say the same thing. The folders
  table becomes `categories` (parent, ancestors, position, archiving) and `items.folder_id` becomes `category_id`; the
  flat categories table, its column and Settings › Categories go. Categories are managed from Items as folders were
  (`CategoriesController`, `/categories`). Counting a category, the report filter and Every site's filter include the
  categories inside it; the accuracy trend and the valuation compare top-level categories. Imports read a Category
  (path) column, with Folder as another name for it because Sortly calls them folders; exports have one Category
  column. The API's items have `category_id` only. Devices keep a `categories` store, and the offline store's version 3
  fetches everything again. The migration carries count scopes and report filters that named folders over, and drops
  the old flat category choices.
* **Consequences.** One way to file an item, and tags for anything that cuts across. Teams that want reports by kind of
  thing use top-level categories or tags. Rolling back restores the structure only (an empty flat table).

## ADR-067 Crew buttons from the business type; your own roles under Advanced
* **Context.** The 2026-12-08 product simplification review (owner-approved; no clients yet, so no data to keep).
  Each role could pick its own crew Home buttons (`roles.crew_jobs`, ADR-034), a checklist of ten in Settings › Roles,
  while every business type already sets sensible ones. The Roles page also led with Add role, and listed the built-in
  roles, which most teams use, among custom ones with their full permission checklist.
* **Decision.** Crew Home buttons come only from the business type (`Organizations::Presets` `crew_jobs`), less any job
  the person can't do there (`Crew::Jobs.available?`: permissions and modules). The per-role picker, `roles.crew_jobs`
  and its params are removed; a role keeps only the crew screens switch, which now lists the buttons it brings. The
  full app's Use stock and Restock vans follow the business type alone. Settings › Roles lists the built-in roles
  first; making and editing your own roles is under an "Advanced: your own roles" disclosure, open once there are
  some. Permissions, custom roles and authorization are unchanged. There is no user-editable wording: presets supply
  it (write-off and use labels, the frontline role's name).
* **Consequences.** One less setting to explain, and crew Homes match the business type everywhere. A team that wants
  a button gone changes what the role allows, or the business type's set changes for everyone. Custom roles are a
  click further away, but the invitation and Hide costs still point to them.

## ADR-068 Till sales are a kind of import
* **Context.** The 2026-12-08 product simplification review (owner-approved; no clients yet) found two ways to import
  a file: Imports, for items and stock, and Sales imports (ADR-034), with their own table, pages and routes, offered
  where the business sells over a counter (ADR-062). Both read a CSV or Excel file and preview it before stock
  changes, but only Imports let people correct how the columns were read.
* **Decision.** Imports have a kind (`imports.kind`): items, or sales, shown as **Sales or usage** on Import a file and
  preselected by Import sales on Imports. A sales import has the same steps as any import: upload, match columns (SKU,
  Barcode, Item name, Variation, Quantity sold or used, Location, Date, guessed from a till's headings), choose where it
  sold, check, preview, then Take off stock in `ImportJob`. The matching, the adding up per item and place and the
  taking off are the old code moved (`Sales::Parse`, `Sales::Apply` and `SalesImport` became `Imports::Sales::Parse`,
  `Apply` and `Lines`), so each line is still one "Used or sold" (or "Returned") change through
  `Inventory::Adjustment`, with the same note, lot, approval and negative-stock rules; tests recorded side by side with
  the old code show the same movements. Each row keeps its item, place and result, and the file's SHA-256
  (`imports.checksum`) still stops the same file coming off stock twice. A sales import needs Import data and Change
  stock; where it sold is one of the places the person can change stock at, and the changes are recorded as made by
  whoever chose Take off stock. The dates only say which days the file covers: backdating would split a line by day
  and change what is recorded. The kind is offered where `sells_over_a_counter?` (the business type, or a sales import already made), and
  from any link that asks for it. Idempotency keys are `import:<id>:sales:<item>:<place>`, since the old
  `sales:<id>:…` keys stay in the ledger and could match a new import's id.
* **Consequences.** One import screen to learn and keep up. Sales imports gain column matching, the download of rows
  with problems and a notification when stock has come off; a big file no longer holds the page open. The
  `sales_imports` table is dropped with its rows rather than copied into imports; audit events about them read as
  deleted records.

## ADR-069 Six reports
* **Context.** The 2026-12-08 product simplification review (owner-approved; no clients yet, so no saved views,
  exports or links to keep working) found sixteen reports where a small team needs six. ADR-062 only hid ten of them
  under More reports. Several were the same records cut another way: transfers and waste are stock movements, the
  locations report is stock on hand by place, and count differences and the accuracy trend come from the same counts.
* **Decision.** Reports lists six: **Inventory on hand** (by item, or by location), **Inventory valuation**, **Low and
  out of stock**, **Stock movements** (all changes, transfers, or waste and write-offs), **Count accuracy and
  differences** (by count, differences, trend) and **Stock usage and inactive inventory** (used, or inactive). The
  purchase order, check-out and job reports stay and follow their modules. A report with views declares them
  (`Reports::Base.views`), each an existing report class, so their queries, rows and totals didn't change; `view` is a
  filter, kept by saved views, exports and file names. **Inactive** (`Reports::InactiveStock`) reuses Usage's dead stock
  query: stock on hand with no movement in 90 days (any number of days; a count's adjustment or a correction fixes the
  record and doesn't count), or, with "Nothing used or sold", no usage, which is the old dead stock. The audit log and
  user activity move to **Settings › Security & audit** with the same filters, saved views, downloads and permissions
  (view reports and view the audit log). A migration points saved views and exports of the old reports at the new report
  and view, and deletes any it can't. Old report addresses aren't redirected.
* **Consequences.** One place to look for each question, and a shorter Reports page. Totals match the old reports for
  the same filters: `test/models/reports_consolidation_test.rb` compares every view with output the old reports wrote
  before they were folded. The help screenshots of Reports and the audit log need capturing again.

## ADR-070 The counter's scanner head: scan to find, click to count
* **Context.** Counting one at a time (ADR-056, ADR-058) is a hand tally clicker, and the owner, counting real shelves,
  was faster clicking than scanning. Scanning was a separate, full-screen camera that counted every code it saw: it hid
  the number being counted, and a camera held over a shelf counted whatever drifted past. Counting is the product's
  core (no clients yet, so the screen could change freely), and frontline staff turn over fast.
* **Decision.** The scanner is part of the counter. A camera window sits at the top of the clicker behind a shutter,
  and a **SCAN** trigger at the bottom reads one code per press (it gives up after 2.5 s); nothing is read until it's
  pressed. A read is any other scan (`scanner:scanned`, mode `count`): count-session counts it (or the pack), offline
  too, and moves the counter to its item, so a scan finds the item and **+1** counts the rest. Green means counted;
  amber means not (a code kept to name later, or one it couldn't place); success feedback waits for the answer. Every
  scan saves at once: the last one shows under the window (the tape) with what it came to and whether it's saved, and
  **Undo** there takes it back off and returns to the item before. With **All locations** chosen, a scan counts the item
  wherever it is in the count, or at the counter's place when it's in several, instead of refusing it. While the
  scanner is open the counter is compact: Next beside SCAN, ten at a time under the keyboard button, a smaller number
  window and plunger, no picture above; the window is as tall as each phone allows with SCAN and Next in view (measured:
  iPhone SE, mini, 6.1" and Pro Max web views). The tab bar's Scan button, and the iOS app's Scan tab, pull the
  counter's trigger while it's on screen. Camera: the iOS app draws it natively (`scan-head` bridge component,
  AVFoundation, codes only from the band around the laser) in a view placed in the web view's scroll view at the
  window's page position, and its side buttons pull the trigger (`AVCaptureEventInteraction`, iOS 17.2+). Browsers and
  the installed web app use `getUserMedia` in the window and read the strip under the line (BarcodeDetector, else ZXing).
* **Consequences.** One instrument with two buttons, and no accidental double counts from the camera. The native
  window needs app 2.2; an older app build gets the full-screen scanner in count mode, as before (its web view can't
  play camera video in place). Android uses the browser camera until it has the component. Hold-to-keep-reading isn't
  done: one press, one read. The help screenshots of counting on a phone need capturing again.

## ADR-071 Pick lists removed
* **Context.** Owner decision, 2026-12-08, from the same product simplification review (no clients yet, so no lists,
  labels or integrations to keep). Pick lists' main use, staging parts for a work order, went with Jobs (ADR-064). What
  was left was a second workflow for taking stock out or moving it: statuses, assignment, due dates, reservations, lot
  allocation, serial picking, a printed sheet, picking offline and a crew button. Kits (on Use stock) already take out
  what a job or service uses in one go, and moves take stock to a bay, van or site. Reservations came only from pick
  lists, and only Move before you buy read them.
* **Decision.** Remove pick lists outright: the PickList, PickListLine, PickListLineUnit and Reservation models and their
  tables (`pick_lists` with its `job_reference`, `pick_list_lines`, `pick_list_line_units`, `reservations`), `Picking`
  (the workflow, lot allocation, the sheet), the pages, routes and the `pick` scan mode, the module in Settings ›
  Features, the permissions `picking.perform` and `picking.manage`, the warehouse crew's Pick an order button, the Needs
  you row for overdue lists, offline picks (`pick.record`, `pick_list.complete`), the help guide and its screenshots, and
  the public site's lines. Move before you buy no longer holds reserved stock back. The migration drops the tables and
  takes the module out of organizations' features, the permissions out of roles, pick list numbering out of
  `number_sequences` and any alerts or notifications about pick lists; rolling it back restores the structure only.
  History stays: the ledger is append-only, so `pick` stays a transaction kind and a movement reason with its label
  (*Picked*), and Usage still counts it, but the ledger takes no new ones (`StockMovement::HISTORY_REASONS`), and
  Activity's and Stock movements' filters only offer what's still recorded. A transaction's `source` reads as none when
  its class is gone (`StockTransaction.polymorphic_class_for`), as an audit event's does (ADR-064). A pick queued on a
  device before the upgrade comes back rejected, saying pick lists were removed, and changes nothing
  (`Sync::Mutations::REMOVED`).
* **Consequences.** Nothing is set aside ahead of use: what's on hand is what's available. Parts for a job are moved
  where the work is, or taken out with a kit and a job reference; there's no assigned list, due date or record of
  shortages. Warehouse crew have four buttons. The Kestrel demo moves its PM and site kits to the bay and the site and
  uses them there, and takes rebuilt components out by serial number.

## ADR-072 The first ten minutes: one place to start, one clock
* **Context.** A walk through sign-up to the first count. A new organization had no places unless example places were
  ticked (off since ADR-032), so the first scan in a count was refused: there was nowhere to put it. And the
  organization's time zone never reached the screen: `use_time_zone` ran before the organization was known, so anyone
  who hadn't picked their own zone saw UTC, while mailers, jobs and the API each read a zone of their own, or none.
* **Decision.** Every new organization starts with one place named after the business (`Organizations::Setup`,
  `main_place:`). With the example places (now on unless turned off), the business type's own premises become that
  place (the café, the shop, the warehouse) and keep what's inside them; rooms without a building go inside it, and vans,
  trucks and job sites sit beside it (`Organizations::Presets.starting_places`). Sample data and the demo keep their
  "Shop"; seeds that build every place pass `main_place: false`. One rule for the clock everywhere (`DisplayZone`): the
  person's zone if they chose one, else the organization's, else UTC, for screens (after the organization is known),
  the API, mailers (from their params), exports and imports, and jobs (per organization). Business days stay on
  `organization.zone`. Recurring counts are checked hourly, each made on its organization's own today.
* **Consequences.** Supersedes ADR-032 on example places being opt-in. Scanning works from the first minute. A count
  with **All locations** chosen keeps a new code without a place, and naming it asks where it was. Places named
  "Shop" or "Café" in tests and guides are now the business's name.

## ADR-073 Finding things: every number, misspellings, places in order
* **Context.** Search stopped at 30 without saying so, found a part only by its name, SKU or barcode (not an OEM
  number kept as another part number or a custom field), and a typo found nothing. Places were listed by name alone,
  so twenty "Shelf B"s couldn't be told apart and "Aisle 10" came before "Aisle 2". No AI services (owner decision):
  only Magpie's own data.
* **Decision.** Items keep two stored, generated columns: `search_vector` (name and SKU, then the vendor's and other
  part numbers and custom field text, then description and notes; punctuation is a space and letter–digit runs are
  split, so lf11355 and LF-11355 find each other) and `search_text` (name, SKU and those numbers, trigram-indexed for
  "part of a number"). Every condition of a search has an index and the barcode and serial lookups run once, so the
  database ORs index scans (30,000 items: 1–17 ms, from 77–115). When nothing matches, each misspelt word is corrected
  to the nearest word the business's own items use (`Items::Vocabulary`: words from `ts_stat`, Ruby's DidYouMean,
  cached), never a number, and the page says what it searched instead; when that finds nothing either, the nearest
  names by pg_trgm word similarity (0.5) are offered before "Add as a new item". `Items::Search` serves the Search page,
  the Items list, the JSON item picker and the Use, Waste, Move, Update stock and Check out pickers; `Item.search`
  (the API) stays exact. Results say how many matched and where most of each is among the places the person can see
  (`Items::MainPlaces`). Places are ordered as a tree (`Location.ordered`: each place by position, then its name with
  numbers counting up, then the places inside it) and named by their full path where they're chosen and by the shortest
  end of the path no other place shares in messages and lists (`Locations::Labels`). Add item warns, without blocking,
  when the name (punctuation aside), SKU, a barcode or a part number is already on an item. "Bin 1-12" under Adding
  several is twelve places, previewed before saving, up to 200 at once (`Locations::NameList`).
* **Consequences.** Typo correction is word by word against the business's own vocabulary; a misspelt code isn't
  corrected (the nearest names may still show it). The offline copy carries `search_text`, so a device finds a part by
  any number too, without correction (the device store is version 4, fetched again once). Names wrap instead of being
  cut off; one-line buttons trim the middle, as the counter does.

## ADR-074 One definition of low, and stock on order covers it
* **Context.** "Low" meant different things on Home's ring, Needs you, the item badges, the alerts, the low stock
  report and What to reorder: out of stock with no minimum counted as at risk, so a café with no minimums saw a red ring
  next to "Nothing needs you". Only What to reorder counted open purchase orders, so an item already ordered stayed red
  and kept alerting everywhere else, and nothing showed what was coming or when.
* **Decision.** Low is at or below a minimum: the item's own (against its total) or a location's (ADR-025). Out of
  stock with no minimum is *Out, not stocked*, not at risk. With purchase orders on, what's on order is each open
  order's (draft to partly received) outstanding quantity in stock units, worked out in one place
  (`Purchasing::OnOrder`); for a location's minimum only orders delivering there or inside it count. An item low
  somewhere is *short* when on hand plus on order is still at or below the minimum, and *On order* when orders cover it
  everywhere it's low. `Items::Health` puts every active item in one group: healthy, low, out (short), on order, out
  not stocked, or no minimum; at risk is low plus out. Home, Needs you, the item list and page, Sites, the API summary,
  the stock alerts and the report read it, and What to reorder lists exactly the low and out items. Covered stock shows
  in the info tone: *On the way* once every order for it is sent, *On order* while one is a draft or waiting. Alerts
  aren't raised or kept for covered stock or items with no minimum; a change to an order re-checks its items, and the
  daily sweep re-checks open stock alerts. Expected dates follow the vendor's lead time from the day it's drafted or
  placed (editable), so late deliveries show. With self-approval off, your own order or stock change isn't offered or
  counted as waiting for you. An approved order can be emailed from Magpie: the PDF goes to the address on the vendor's
  record only, with a copy to the sender, and the order is marked ordered.
* **Consequences.** The numbers add up: Home's ring says what it counts, and the API's `health` gains `on_order` and
  `not_stocked` (`out` and `no_minimum` no longer include out-of-stock items without a minimum). Drafts count as on
  order, as What to reorder always did, so Needs you lists orders not sent yet to keep them from being forgotten. The
  offline item list has no on-order figures, so it can still show a covered item as low until it's back online. The
  `item.low_stock` webhook isn't sent for covered stock.

## ADR-075 Stock screens remember from the ledger, per person
* **Context.** The stock screens started on the first place in the list, often one with none of the item, so Save
  failed with "Only 0 ea there". Use kept the job reference and place in the browser session: it was lost on signing
  in again or switching phone, and the offline screens knew neither. Offline, a form open when the connection went was
  redrawn empty.
* **Decision.** What a person did lately is read back from the ledger, not kept anywhere new (`StockHabits`): the job
  reference on their last use or return today (the organization's day; blank if they cleared it; requests waiting for
  approval count), the five places they changed stock at in the last 30 days, where they last took an item from, and
  where they last moved something to. Changes an approver applied are the requester's habit, not the approver's. A new
  index on `stock_transactions (organization_id, user_id, created_at)` keeps it quick. `Locations::Choices` orders every
  place picker for an item the same way: where it is (with how much), your recent places, then the rest as a tree.
  Taking stock starts where you last took it from if there's still some, else your latest place that has some, else
  where most is. Move's To starts where you last moved something. The device's copy carries the same facts (`person` in
  the catalog), so offline screens start the same way, and a job reference used offline is kept on the device until
  the day ends. A form open when the connection goes is redrawn with what was on it. Updating stock or adding a
  delivery asks for the expiry date of a new lot when the item keeps track of expiry (the web forms only; the API and
  offline changes are checked as before).
* **Consequences.** Nothing to clear or migrate: the habits follow the ledger, including changes that arrive from a
  device later. A job reference carries over for a day even after signing out, on any device; clearing the field on
  the next use stops it. Move always goes back to choosing the next item, even when opened from an item page.

## ADR-076 Undo in the toast
* **Context.** A wrong tap on Use, Damaged or lost, Move, Update stock, a kit or Check out could only be put right with
  a second change (Update stock), or by a manager reversing it in Activity, which needs the right to approve
  adjustments. People made the wrong change and left it, or made a second wrong one. The ledgers are append-only
  (ADR-002), so a change can't simply be taken back out.
* **Decision.** After those changes the toast offers **Undo** for 30 seconds, and only to the person who made the
  change. The toast carries a signed token (`Inventory::Undo.token`, valid a little longer than the toast, for a slow
  connection) naming the transactions, any adjustment request it raised and any check-out; it never names anyone
  else's. Undoing posts a reversal of each transaction through the ledger (`Inventory::Reversal`), noted "Undone by
  <name>", withdraws a request still waiting for approval, marks a check-out *Undone*, and records a `stock.undone`
  audit entry saying what it put back. It needs the permission the change itself needed at each place, not the right
  to approve adjustments (`Inventory::Ledger`'s `permission:`). It's refused, with what to do instead, when: the time
  is up; someone else asks; anything newer has moved that item at that place (undoing would undo the wrong stock); the
  undo would now need approval (an organization that turned approval on since, or a change over the threshold); the
  request was already approved (the approver reverses it in Activity); or the check-out has been returned. A put-away
  after receiving is undone the same way, and its lines are offered again. Undo needs a connection: offline the toast
  says so, and while a change to the same item is still waiting to send from this device it says to remove that under
  Waiting to send instead (`undo_controller.js` reads the outbox; it never writes to it). One partial
  (`shared/_flash`) draws it for every controller (`UndoOffer#offer_undo`), so each needs one line.
* **Consequences.** Activity shows the change and its reversal, and the API's transactions gain `reversal_of_id`. A
  check-out's status can be `undone`, which is neither out nor returned. Undo isn't offered after an offline change
  (it reaches the server later, with no toast), after a replay of the same form, or for a change that changed nothing.
  The 30 seconds are counted on the server; a toast left open in a background tab may offer Undo a little after it
  would be refused, and says why when tapped.

## ADR-077 Invite links: one role, an expiry, a number of uses, and a way to turn it off
* **Context.** A café owner's crew is in a group chat, not a list of addresses; typing each one, even several at once,
  is the slow part of bringing a team in. A link anyone can use is also a way in for anyone it's forwarded to.
* **Decision.** An invite link (`InviteLink`) is made on Invite people with that form's role and places, and lasts 1,
  7 (default) or 30 days for 1 to 50 people (default 10). Only people who can invite (`members.manage`) make, see,
  copy or turn off links, on Settings › People; the token is stored as a SHA-256 digest to find it by and encrypted
  (Active Record encryption) so it can be copied again. A link can't be for Owner, nor for a role with more than its
  maker's permissions. Joining (`/join/<token>`) makes the membership with the role and places and counts one use under
  a row lock; it refuses when the link has expired, is used up or was turned off, when the plan has no seat left (seats
  are checked at joining, not reserved by the link), and for someone suspended there or removed from it (the
  `membership.removed` audit event: a link in a group chat may still reach them, so they come back only by an emailed
  invitation). A new account confirms its
  email as any sign-up does, since the link doesn't prove the address. Turned off on the demo site and in the demo
  account (`not_in_demo`). Audit events record each link made, turned off and joined through.
* **Consequences.** A forwarded link can let in someone unexpected until it's turned off or runs out; the People page
  shows who joined, and the uses and expiry bound it. Owners are still invited by email. On a copy without open
  sign-up, a link is a way to make an account, as an emailed invitation is.

## ADR-078 Forecasting from usage: Magpie's own arithmetic, kept in a table
* **Context.** Minimums were guesses typed once and rarely revisited, so items ran out before an order could arrive
  and others sat at minimums worth a year of use. Magpie had the history to say how fast things go, but nothing read
  it. Smart features are worked out from Magpie's own records only: no AI services, models or outside predictions.
* **Decision.** An item's daily rate (`Inventory::Forecast`) is what left and isn't coming back over the last 90 days,
  or since its first record if that's later: used or sold, picked (before pick lists went), thrown out, damaged or
  lost, and check-outs marked lost (dated when they went out). Stock brought back counts against it. Counts,
  corrections, moves between your own places, deliveries, imports, found stock, check-ins and anything undone or
  reversed aren't usage. Each use counts half as much every 28 days, divided by the same weights over the history, so
  a steady rate comes out as itself. Under 14 days of history or fewer than 3 uses there's no rate ("not enough history
  yet"). A place with its own minimum (ADR-025) gets its own rate, from use there and inside it. Rates are worked out
  in one SQL statement per organization and kept in `usage_rates` (`UsageRate`, public to the rest of the app): every
  night at 5am UTC, and for the items a use, write-off, brought-back stock, reversal or lost check-out touched. Days left
  are on hand ÷ rate, worked out when read. The suggested minimum is rate × (lead time + 7 days to spare), rounded up
  to a whole number once it's 1 or more; the suggested reorder amount is 4 weeks' use, in whole order packs. A minimum is
  suggested again only when it's under half or over twice the suggestion and 2 or more off. The lead time is the
  vendor's as typed, else learned (`Purchasing::LeadTimes`: the middle of the last 10 orders' days from placing to first
  delivery, in the organization's days, once 3 have arrived), else 7 days assumed; whichever it is, the words say so.
  Learned lead times stand in for expected dates when none is typed and are offered on the vendor's page with one tap
  (audited); they never replace what someone typed. Seasonality is said only with a year of history and when the
  coming 4 weeks last year used at least twice the recent rate. The item page, the items list (Runs out column, sort
  and filter), Home's Needs you (one row: items that run out before more can arrive), What to reorder (4 weeks' use
  instead of just reaching the minimum, where there's no Usually reorder) and the items API (`forecast`) read it. Set
  suggested minimums previews every suggestion, editable and filterable; nothing is saved until confirmed, each
  change is audited under one batch, and the batch can be put back for a day where nobody has changed it since.
  Suggestions that lower a minimum start unticked. ADR-074's definition of low is unchanged.
* **Consequences.** Sorting 30,000 items by when they run out is a join, not a calculation, and a stock change works
  out only the items it touched (one organization's refresh takes milliseconds, the demo's 30,000 items about 60 ms).
  Rates can be a day behind for changes that don't go through the ledger (a check-out returned as lost refreshes at
  once; an edit to a place's dates doesn't). Usage rates aren't in Export everything: they're worked out again from the
  stock history. Items used in bursts (a big job every quarter) get a rate that's honest about the average and wrong
  about the next week; the words always say what the number is based on.

## ADR-079 Alerts that help: grouped, self-clearing, told once; approvals in money; counts often off
* **Context.** Needs attention was a flat list: a vendor's 193 low items were 193 rows, each dismissed one at a time,
  and a dismissed alert came back the next morning or at the next stock change. Several kinds never cleared themselves
  (a lot used up, maintenance done, a check-out lost or given more time, a count's date moved). Every alert was its own
  notification, email and push. Approval limits were in units only, so 2 pumps and 2 washers were judged alike, and an
  approver saw the change but not who usually asks or what the last count found. Nothing pointed at items whose counts
  keep disagreeing with the record.
* **Decision.** Smart parts come from Magpie's own records only.
  *Grouped.* Needs attention groups open alerts by kind, and low and out of stock by the item's vendor, counted in one
  grouped query (`Alerts::Groups`), only what the person may see (`Alert.visible_to`). A stock group offers **Order
  these** (with purchase orders, drafts through What to reorder's drafting for those items and that vendor only; without
  them, that vendor's Low stock report), **Move before you buy** when another place can spare it (the rebalance), and
  **Dismiss all** (confirmed; who and when are kept, with an `alerts.dismissed` audit entry).
  *Dismissed stays dismissed.* An alert is open, dismissed or resolved. A dismissed alert counts as current: it isn't
  raised again while its condition lasts. It comes back only when it gets worse (low becomes out, expiring becomes
  expired) or clears and happens again; getting better carries the dismissal over (out back to low).
  *Self-clearing.* Every kind clears when its condition does and keeps why (`resolution`): back above the minimum,
  covered by an order, minimum removed, archived, lot used up, maintenance done, unit gone, returned, lost, undone, date
  changed, count finished or reviewed. The records' own changes clear them at once (items, check-outs, serial numbers,
  counts); the daily sweep catches the rest. Needs attention says **Cleared today: N**, by why; a low alert replaced by
  out of stock isn't counted.
  *Told once, one line per kind.* Nothing is sent as alerts open. Every 10 minutes (`AlertSummaryJob`) the open alerts
  nobody has been told about are claimed under a row lock and sent as one notification per kind per person, with the
  count and what to do ("14 items went low or out of stock · 1 out of stock · Order these"); one alert keeps its own
  words. Alerts that cleared, were dismissed or were covered by an order (ADR-074) before then are never told. An
  organization can hold them overnight (quiet hours on its own clock, 9 pm to 7 am unless it chooses others); they're
  off unless turned on, because a site that works nights needs to hear at once. Who hears is as before (roles, a location minimum's places, a
  check-out's holder, a count's counters, else anyone who counts); how follows each person's settings. The emailed
  summary is one line per kind with an action link.
  *Approvals in money.* `adjustment_approval_value_threshold` (quantity × the item's cost) sits beside the units limit.
  With neither, every change waits; with one or both, a change waits when it's over either. An item with no cost can't
  be judged in money: under a money limit alone it waits; with a units limit too, units decide. Undo uses the same rule,
  so it still refuses when putting a change back would need approval. The approver sees who asked and their role, the
  value and the limit it's over (costs only to people who see costs), stock before and after, the last count there,
  the last 5 changes there and the requester's last 10 decided requests (`Inventory::ApprovalContext`).
  `po_approval_threshold` is labelled as the order's total.
  *Counts often off.* Each counted line keeps its difference at completion (`stock_count_lines.variance`, backfilled).
  An item is often off when its record was wrong (as accuracy counts it) in 3 of its last 4 counts within a year, or in
  2 whose differences come to 250 or more at its cost; a place when a third of its lines (3 at least) were wrong in its
  last 4 counts (`Counts::OftenOff`). The item page, Counts and the review flag them; Counts offers a spot check now or
  **Count them every week** (one weekly schedule, "Often off", added to each time). The flag never shows what was
  expected; on a blind count's review only approvers see it.
* **Consequences.** Alert rows gain `dismissed_at`, `resolution` and `notified_at`; the open-only unique index becomes
  one on open or dismissed. Existing dismissed alerts stay dismissed; existing alerts count as told. People get fewer,
  later notifications (up to 10 minutes, or the morning). Maintenance alerts are only for units in stock or checked out.
  An overdue count with nobody assigned is told to anyone who counts. The API is unchanged.

## ADR-080 Fewer taps: usual amounts, suggestions and the shopping list, from Magpie's own records
* **Context.** The same people take the same amounts of the same things, lend the same tools to the same people, and
  use the same parts together on a job, and still typed each one every time. Use started at 1, Check out started on
  the person checking out (so a slip lent the tool to yourself), a kit had to be thought of and built by hand, and
  search ranked a part you use daily under ones nobody touches. A café without purchase orders had a low stock list
  but no way from it to the shop and back. Smart features may only use the organization's own data: no AI service or
  third party (owner decision).
* **Decision.** Everything is read back from the ledger and the check-outs, as ADR-075 does; nothing new is stored but
  the kits people turn down.
  * *Usual amount* (`StockHabits#usual_quantity`): the amount this person entered most often in their last 10 uses (for
    Use) or write-offs (for Damaged or lost, any write-off reason) of the item in the last 90 days; a tie goes to the
    latest. Their own changes and their requests waiting for or given approval count; changes an approver applied are
    the requester's (ADR-075). Kit lines (`use-kit:` keys) and undone changes don't count. Use and Damaged or lost
    start there and say "Your usual: …" when it isn't 1; a typed quantity or a whole lot still wins. The device's copy
    carries the usual amounts that aren't 1 (`person.usual_use`, `usual_waste`), so offline starts the same. Kits keep
    their own amounts.
  * *Who usually takes it* (`Checkouts::UsualHolders`): the people and team members a tool was checked out to most in
    the last 180 days, most check-outs first and then the latest, up to three, leaving out the person checking out,
    archived people, members no longer active and undone check-outs. They're one-tap choices above **Who's taking
    it?**, which starts empty; choosing yourself shows a warning, not an error, because lending to yourself is allowed.
    Offline, the device gets the same for the 500 tools checked out most recently.
  * *Make a kit?* (`Kits::Suggestions`): a job is a job reference (ignoring case) on one day in the organization's time
    zone. Items used on the same jobs at least 3 times in the last 90 days, not undone, active and not serialized, are
    grown into sets of up to 8, most jobs first, then larger sets. A set is left out when an active kit already has all
    of it, when it's inside a set someone turned down (`kit_suggestion_dismissals`: the organization, the sorted item
    ids, who; one row per set, for the whole organization), or when it's part of a larger suggestion. Kits shows three;
    after a Use on a job, the one with that item is offered once. **Make a kit** prefills the form (name from the items,
    usual amounts per job) to review and save. Only for people who can manage items. Businesses that don't use job
    references get no suggestions.
  * *Search* (`Items::Search#ranked`): within each tier (exact, starts with, contains, the rest) items this person
    changed lately come first, latest first, then the name and id as before (no collation ties). "Lately" is the last
    30 days (`StockHabits::RECENT_DAYS`); counts and reversals don't count. One `LEFT JOIN` on a grouped subquery that
    the person index serves; still two queries for a page of results.
  * *Shopping list* (`ShoppingList`): with purchase orders off, what's low or out by ADR-074's definition, at a place's
    own minimum or across all places, where the person can change stock. How much: **Usually reorder**, else about 4
    weeks' use where there's enough history (ADR-078, as What to reorder), or the whole units that bring it back above
    the minimum if that's more (at the minimum is still low). Where it goes: the place
    of a place's own minimum, else where most of it is among the person's places, else their latest place (ADR-075),
    else the first. Grouped by the
    item's vendor ("No store set" last). Ticks are kept on the device (`localStorage`, cleared with the device's other
    data and once added). **Add what I bought** records each ticked line as a receipt (note "Shopping list") through
    the ledger in one database transaction, all or nothing, with one Undo for them all (ADR-076); approval rules apply
    as to Update stock. With purchase orders on, the list points to What to reorder instead.
* **Consequences.** No settings and nothing to migrate but one table; the suggestions follow the records, including
  changes sent from a device later, and a person's usual shifts as they change. A usual amount is a starting point, so
  a mistyped "40" repeated a few times becomes the start until it stops being the most common. Suggestions need some
  history: a new organization sees none for a while. The shopping list doesn't track partly bought lines or prices;
  buying through vendors is what purchase orders are for.

## ADR-081 The Scan button opens a lookup scanner: the counter's scanner head, to see what a code is
* **Context.** The main Scan button (the web tab bar's, the iPhone app's Scan tab) opened a full-screen camera that
  read whatever came into view and went straight to it, so each lookup was a new screen and back again. Counting had
  meanwhile got a scanner built into the clicker (ADR-070) that reads one code per pull of a trigger, which the owner
  liked, and asked for the same instrument for looking things up.
* **Decision.** The Scan page (`/o/<org>/scan`) is that scanner head on its own: the camera window behind its shutter,
  the tape under it and **SCAN** at the bottom, with the counter's look in both themes and none of its counting parts.
  One pull reads one code and gives up after 2.5 s, as counting does (`scan_head_controller.js`, mode "lookup"). A read
  is looked up (`POST /scan`, mode `lookup`, which now also sends what's on hand as the app writes it, the SKU, where
  most of it is among the places the person can see and in how many, the picture, and a serial number's state); the
  light waits for the answer and goes green for anything found, amber for a code that's nothing, and the tape says what
  it is, without leaving the page. Tapping it opens the item or place; an unknown code offers **Create an item with this
  barcode** to people who can add items. The tape keeps the last answer, the three before it are listed under the
  scanner, and each is read out. **Type a code** stays under the scanner and shows its answer the same way, as does a
  hand scanner; a computer puts the cursor in it, a phone doesn't (its keyboard would cover the scanner). The tab bar's
  Scan button, **Scan** on Home and Search's and the item list's scan buttons, the ones that only look a code up, go to
  the page with `?open=1`, which opens the camera at once, and on the page (or with the counter on screen) they pull the
  trigger instead; scans that fill in a screen keep the full-screen scanner. In the iPhone app (build 33) the Scan tab
  does the same: it pulls the scanner head on screen, else routes to `/o/<org>/scan?open=1` for the organization on
  screen (`/go/scan?open=1` elsewhere), which the path configuration pushes onto the current tab rather than presenting
  as a modal, so the Scan tab stays in view; the page uses the `scan-head` component and the side buttons unchanged. The
  home-screen Scan shortcut opens `/go/scan?open=1` too. The service worker keeps the page; offline, or when the server
  doesn't answer within 5 s, a code is looked up on the device's copy (ADR-048): items by label code, barcode or SKU and
  places by label code, marked "on this device", and anything else says it needs a connection.
* **Consequences.** Looking up several things is one screen and one button, the way counting is. Older app builds (the
  App Store's before 33) still present their full-screen scanner from the Scan tab and hand the code to `/go/scan`,
  where the page shows it on the tape; on the page itself their scanner head opens that full-screen scanner in lookup
  mode. Android works the same way until it has the `scan-head` component. Serial numbers aren't on the device, so they
  need a connection. The full-screen scanner stays for scans that fill in a screen (choosing the item on the stock
  screens, counting from the list, receiving serial numbers, a barcode box) and for older app builds. The help's
  screenshot of an unknown code needs capturing again.
* Superseded in part by ADR-082: choosing the item on the stock screens and receiving serial numbers have the scanner
  head built in, instead of the full-screen scanner.

## ADR-082 The scanner head built into the screens whose scans fill them in
* **Context.** After the Scan page (ADR-081), the scans that fill in a screen still opened the full-screen camera:
  **Scan an item** on Update stock, Move stock, Check out and Add what came in, **Scan it** on Use stock and Log waste,
  and **Scan** beside each serial-numbered line when receiving an order. That covered the screen being filled in, read
  whatever came into view, and on a delivery opened one camera per line. The owner asked for the counter's instrument
  there too, built into the screen.
* **Decision.** Those screens have the scanner head in place of their scan button (`shared/_scan_head`): the camera
  window behind its shutter, the tape and **SCAN**, with the counter's and the Scan page's look, compact (a shorter
  window and trigger, a one-row tape) so the search box and the order's lines stay close. It starts shut and never
  opens the camera on arrival; the first press of **SCAN** opens it, as on the counter and the Scan page, and each press
  after that reads one code and gives up after 2.5 s. `scan_head_controller.js` is the same controller in a new mode
  each time: every mode but counting waits for the page's answer (`<mode>:scan-result`), and the light goes green or
  amber with it.
  * **Choosing the item** (`pick_scanner_controller.js`, the screen's own mode: `adjust`, `move`, `checkout`, `deliver`,
    `use`, `waste`): a read is looked up as the full-screen scanner did it (`POST /scan` with the mode). An item goes
    green with its name on the tape and the screen carries on to it (`next_url`); a place's label on Update stock, Add
    what came in and Move stock does what it did (starts there), and the screen it comes back to keeps the place on the
    tape; on Use stock, Log waste and Check out a place's label is amber ("That's a place"), since it chose nothing
    there. A code that's nothing is amber, "We don't recognize" and the code, with **Create an item with this barcode**
    for people who can add items, and the scanner stays ready. The search for choosing by name is unchanged. Drawn
    offline (ADR-049) the chooser has the same head in `choose` mode, and the item is found on the device.
  * **Receiving** (mode `receive`, `receive_controller.js`): one head for the order, shown when a line takes serial
    numbers. Each press adds one serial number to the line it's for: the one whose **Scan** was pressed or whose box was
    clicked in last, the line on screen one at a time, or the only serial-numbered line. **Scan** beside a line now
    sends the scans there and opens the camera (brought into view). The tape says where scans go before the first one,
    then the serial number and the item it went to with how many are entered; amber for one already in the list for
    that item (a serial number is one unit of its item) and for a scan with no line chosen ("wasn't added: choose Scan
    beside the item it belongs to"). The camera stays open between presses. Nothing here needs the server, so it works
    offline as receiving does (ADR-051).
  The tab bar's Scan button and the iPhone app's Scan tab press **SCAN** on these screens (`MagpieScanHeadPull`), as on
  the counter and the Scan page; the side buttons do too. A hand scanner's codes, and an older app's full-screen
  scanner's, take the same path as before: through the full-screen scanner's lookup on the stock screens, and onto the
  receiving tape.
* **Consequences.** Scanning on these screens is the same instrument everywhere. Older app builds (no `scan-head`
  component) still get their full-screen scanner from the head, in the screen's mode: one code to choose an item,
  continuous for receiving. The full-screen sheet stays for counting from the list (**Scan to count**, **Scan the first
  item**), a barcode box's scan button and older app builds. A press of **SCAN** with the shutter closed opens the
  camera without reading, as on the counter. The help's screenshots of these screens need capturing again.
  *Superseded in part by ADR-083:* the sheet is gone, and a hand scanner's code shows on the head's tape.

## ADR-083 The scanner head everywhere, and no full-screen camera on the web
* **Context.** After ADR-082 the web's full-screen sheet (the layout's `dialog`, `scanner_controller.js`'s camera) was
  left for counting from a count's list, a barcode box's scan button (an item's **Add a barcode**, the new item form,
  the offline item form) and the codes that came in without a head: a hand scanner's and an older app's. It was a
  second camera to keep working, with its own reader, picker, flashlight and typed-code box, and the item page's scan
  button never filled its box (it looked for an id the box didn't have). The owner asked for the new camera everywhere,
  with each screen scanning as it did.
* **Decision.** Every scan on the web goes through a scanner head (`scan_head_controller.js`); the sheet, its CSS and
  its camera code are removed.
  * **A barcode box** (mode `capture`, `capture_scanner_controller.js`, `shared/_capture_scanner`): the scan button opens
    a compact head under the box, camera on. One press reads one code into the box (focused, with input and change
    fired, as typing it would) and the head puts itself away; nothing read is amber and it stays out. The button says
    whether it's out (`aria-expanded`) and puts it away when pressed again. The same on the item page, the new and edit
    item forms and the item form drawn offline (`offline_item_form.js`).
  * **A count's list** (mode `count`): a head at the top of the list, shut until wanted; on a phone or tablet it stays
    at the top of the screen while open, with each scanned line brought in under it and SCAN kept above the tab bar.
    **Scan to count** opens it; **Scan the first item** switches to the list (not remembered) and opens it. Each press
    goes through count-session's scan handling as before (an item or a pack, a place's label switches places, a code
    that's not in the count is kept to name later), and the list jumps to the line and marks it (`count-line-scanned`),
    offline too. The tape is count-session's, drawn on every head that has one, with Undo. The counter one at a time is
    unchanged.
  * **The tab bar's Scan button** presses the head on screen: an open one first, then one in view, then any shown.
    With none, it opens the Scan page (ADR-081). `MagpieScanHeadPull` goes away when the last head does.
  * **Codes that don't come through a head's window** (a hand scanner's, an older app's full-screen scanner's) are
    offered to the screen's head as `scanner:handed`: a head in that mode takes it onto its tape (reading it as SCAN
    would when open, answering it on the tape when shut). Counting and receiving take them as before. With no head,
    `scanner_controller.js` looks the code up (`POST /scan`) and opens what it is; a code that's nothing, or any code
    offline, opens the Scan page with it (`/scan#code=`), which looks it up there, on the device when offline.
  * **Torch and photos move into the head.** A flashlight button shows on the window when the camera's track offers
    `torch`, and goes off with the camera. When the camera can't start (blocked, none, not https), the head says why
    and offers **Scan from a photo** (BarcodeDetector, ZXing otherwise); a code read from it is a scan like any other.
    The camera picker and the sheet's typed-code box aren't carried over: the head uses the back camera, and each
    screen keeps its own way to type (the Scan page's box, the barcode box, the search).
  * **The Android app** (`Hotwire Native Android`, which has no `scan-head` component) uses the head's camera in the
    page: `MagpieWebChromeClient` grants the page `RESOURCE_VIDEO_CAPTURE` for Magpie's own origin once the app has
    the CAMERA permission, asking for it (with the reason first once it's been turned down). If the page still can't
    have the camera, the head falls back to the app's full-screen scanner (`MagpieNative.scan`), and every head does
    until the web view loads the app afresh (`lib/camera_choice.js`). The native barcode-scanner component stays.
  * **Older iPhone builds** (no `scan-head`) keep their full-screen scanner everywhere, in the screen's mode: one code
    for a barcode box or choosing an item, continuous for counting and receiving.
* **Consequences.** One camera on the web, so the reader, the flashlight and the photo fallback are fixed once. Leaving
  the app shuts the head, and coming back leaves it shut (a press opens it again), as on the counter. The help's sheet
  screenshots are deleted; the head's are added to the screenshot script (`scanning-barcode-box-phone`,
  `camera-blocked-phone`) for capturing.

## ADR-084 Found in search, in AI answers and in link previews
* **Context.** The owner wants many more people to find Magpie. The public site (ADR-036, ADR-038) had titles,
  descriptions, a sitemap and structured data on the home page, but a link to any page previewed as a raw screenshot
  (WebP, the wrong shape; phone shots were tall) with no size or description of the picture, and titles with an
  apostrophe came out as `What&#39;s new` (the title was escaped twice). Only the home and open source pages had
  structured data; the industry pages were titled in the business's words ("Cafés & restaurants") rather than what
  people search for, and their descriptions repeated themselves. AI assistants (ChatGPT, Claude, Perplexity, Google's
  AI answers) had nothing written for them.
* **Link previews.** Every public page names a card (`content_for :share_card`, the home page's when unset):
  `Marketing.share_cards` lists 25, one per page or kind of page (home, features, compare, open source, the beta, each
  business, help and each help chapter, what's new, the legal pages). Each is a 1200 × 630 PNG under 300 KB (WhatsApp
  skips larger), drawn by `share_cards/show` with the app's own styles, logo and real screenshots, and captured by
  `bin/rails runner script/share_cards.rb` into `app/assets/images/share`. Re-run it when a card's words or the
  marketing screenshots change. The page and its route exist only in development and test. `layouts/_share_meta`
  writes the canonical address and the Open Graph and X tags (title, description, image with its size and alt text),
  for the public site and, on magpieinventory.com, for signing up and signing in; never inside the apps.
* **Search engines.** Titles lead with what people search for and stay near 60 characters: the home page is an
  "Inventory app for teams with stock in more than one place", compare is a "Sortly and Trakr alternative", and each
  business has a `search_title` and `search_description` (`Marketing::Industry`) while its heading keeps its own
  words. Structured data goes in the public layout's `<head>` (`marketing_structured_data`), so the same views inside
  the app add none: the home page names the maker (`Organization`), the site (`WebSite`, for the site name in results),
  the product (`SoftwareApplication`: platforms, version, release notes, the App Store listing, the source, and price 0
  only while the beta runs) and its questions (`FAQPage`); every other page has breadcrumbs, and each guide is a
  `TechArticle`. The sitemap adds the guides' front page and the date of the last version.
* **AI assistants.** `/llms.txt` (llmstxt.org) says what Magpie is and links every page, business and guide with a line
  about each; `/llms-full.txt` adds every feature and every guide in full. Both are built from the site's own words
  (`Marketing`, the guides), so they say what the pages say. Each guide is also Markdown at `/help/<guide>.md`
  (`HelpArticle#markdown`), linked from the guide's `<head>`, with screenshots and links as full addresses. robots.txt
  already lets every crawler read the public site; it stays as it was.
* **Not done here.** No ratings or reviews in the structured data (there aren't any), no Google Play link until the app
  is public there (it is, and it's linked: ADR-093), no change to the visible pages' words beyond titles. Registering the site with Google Search
  Console and Bing Webmaster Tools (Bing's index also feeds ChatGPT search and Copilot) is the owner's to do.

## ADR-085 More pages people search for: every business type, each competitor, and inventory guides
* **Context.** After ADR-084 the site was easier to read for search engines, AI assistants and link previews, but it
  still had few pages to find: six of the 14 business types had a page, one page compared Magpie with both Sortly and
  Trakr, and nothing answered the questions small businesses search before they've heard of any product ("how to do a
  stock count", "cycle counting").
* **Industry pages.** Six more in `Marketing::INDUSTRIES`, for the business types without one: warehouses,
  construction, auto repair and body shops, shops and retail stores, office supplies, and small businesses. (Café and
  restaurant share a page, facilities is the maintenance stores page, and general inventory isn't a kind of business.)
  Each has its own example business in `db/seeds/industry_examples.rb` and `Demo::BUSINESSES`, so its screenshots
  (`script/marketing_screenshots.rb`, light and dark) and its demo show that business, not another. A page's "Ready on
  day one" box lists the tool check-out buttons only when the type starts with check-outs on, as a new organization
  does (`marketing_crew_buttons`); before this the tools and equipment page listed them though that type starts without it.
* **Competitor pages.** `/sortly-alternative` and `/trakr-alternative` (`Marketing::COMPETITORS`, `home/alternative`):
  what Magpie adds, where they're ahead, every row of `COMPARISON` for the two of us, how to move across (from the
  moving guides), questions with `FAQPage` data, and the same sources and dates as `/compare`. Every claim comes from
  the existing research; nothing new is said about them, and no prices. `/compare` is now titled
  "Magpie vs Sortly vs Trakr", so it doesn't compete with the new pages for "alternative", and links to both.
* **Inventory guides.** `/learn` and `/learn/<guide>` (`LearnArticle`, Markdown in `app/content/learn`, rendered by
  `SimpleMarkdown` like the help guides): eleven guides to counting, cycle counting, blind counts, accuracy, reorder
  points, spreadsheets, FIFO and FEFO, tools, vans, waste and several locations. Each is useful whatever the reader
  uses today, and ends with "Doing it in Magpie", which says only what the help guides say and links them. No
  statistics, studies, quotes or legal rules; numbers only in made-up worked examples. Each is an `Article` in
  structured data with the date it was last checked, Markdown at `/learn/<guide>.md`, in `llms.txt`,
  `llms-full.txt` and the sitemap, and has its own link-preview card. They're the public site's, so only with
  `PUBLIC_SITE`; the help guides stay the product's manual, inside the app too.
* **Header and footer.** Industries opens as two columns; Learn is in the header; the footer has Compare and switch
  (with both alternatives) and Learn columns.

## ADR-086 The demo account is a café, with a photo on every item
* **Context.** The demo account (ADR-046) was Demo Hardware Co: the sample workspace's 12 hardware items, none with a
  photo, so every list and item screen, and every screenshot taken of them, showed grey placeholder boxes.
* **Decision.** The demo account is **Daybreak Coffee**, made from the café preset (`use_case: "cafe"`) and filled by
  `Demo::Cafe`: 18 items, each with a photo. Coffee and tea, milk and cream by lot with expiry dates, pastries in the
  freezer and on the counter, cups and lids by the sleeve and the case, and an espresso machine, two grinders and three
  coffee urns by serial number with service dates, one urn lent out for catering. It also has some waste, a resolved
  food count and a full count in progress. All stock goes through the ledger like anyone's. The nightly rebuild keeps
  the account's address; an old Demo Hardware Co organization is replaced at the café's own address. The development
  seeds give `demo@example.com` the same café, and `Demo::BUSINESSES` lists it for the demo site.
* **Photos.** In `db/demo/cafe`, one per item, named by the item's photo key. Every one is public domain or CC0 (from
  rawpixel and StockSnap, listed in `CREDITS.md` there), cropped square, 800 px or smaller, about 1 MB in all. Photos
  with a brand name or logo in view were turned down. They're attached on every rebuild, and `Organization#purge!`
  removes the old ones, so storage doesn't grow.
* **Why a café.** Food and drink look good in a photo and are easy to find free of logos, and a café uses more of
  Magpie than hardware: lots and expiry dates, waste, packs, counts, and equipment that's serviced and lent out.
* **Rejected:** generated images (Magpie uses no AI services, and they read as fake); photos of branded products (logos in the
  screenshots); keeping hardware and finding photos for it (few free photos without a brand on the tool).

## ADR-087 Photos load fast: kept on the device, sized at upload, fewer queries
* **Context.** With a photo on every demo item (ADR-086), a list's photos took about half a second to appear. They
  were small (160 px WebP thumbnails, 3.7 KB on average; 800 px for an item's page, about 20 KB), so the time went on
  serving them. Every file goes through `AttachmentsController`, which checks the person may see it: production's logs
  showed 11 queries and about 50 ms per thumbnail, 150 to 270 ms when a list asked for 18 at once on the one small
  server, and up to 750 ms when an item's page made its 800 px size on first view. The browser kept each file five
  minutes (`private, max-age=300`), then fetched them all again.
* **Kept a year on the device.** Files are sent with `private, max-age=31536000, immutable`. What's at an address
  never changes (a new photo, logo or file is a new blob with a new signed id, and a variant's name is in the
  address), so a long cache can't show something stale. `private` keeps it out of shared caches. The trade-off,
  accepted: someone who loses access keeps what their browser had already loaded; anything else is checked as before,
  and a refused file is a 404 with no long cache.
* **Sized at upload.** An item photo's two sizes are `preprocessed: true`: Active Storage makes them in a background
  job (`ActiveStorage::TransformJob`) as the photo is added. A size not made yet (a photo added before this, or its
  job still waiting) is made on request as before. Logos and profile photos keep making theirs on first view: one
  small image each, rarely on a list.
* **Fewer queries.** A thumbnail already made takes 8 queries instead of 11: the four every signed-in request makes
  (person, session, organization, membership), the file, its attachment and item, and the thumbnail's file in one
  joined query where Active Storage took three; the file is no longer loaded twice. Merging the file with its
  attachment would mean copying how Rails reads signed ids, so it stays a separate query. `photo_serving_test` counts
  them.
* **Rejected:** public file addresses or a CDN (ADR-046 and the original design: every file is checked); serving files
  outside Rails (the check needs the session and the organization).

## ADR-088 The service worker keeps photos, for the iPhone app
* **Context.** After ADR-087, going back from an item to the list in the iPhone app (2.1.0, iOS 18.7) still fetched
  every photo on the list from the server: production's logs showed all 18 thumbnails asked for again on each return,
  with no request for the list page itself (Turbo redraws it from its saved copy). The server's answer was right
  (`private, max-age=31536000, immutable`, checked through Puma and Thruster), and neither Chrome nor WebKit on a Mac
  asked again doing the same thing with the service worker running. Something in the app's web view on iOS doesn't
  reuse those copies; we couldn't tell what from outside it.
* **Decision.** The service worker answers photos itself: `/files/…` with a variant (`thumb`, `medium`, `icon`), under
  an organization or not, comes from its `photos-v1` cache once shown, and from the server the first time. Only a
  photo is kept (a 200 image, not a refusal or the sign-in page a signed-out request is sent to), at most 600 of them,
  the oldest going first: a few megabytes. Full-size originals and other files aren't kept. The worker is served by the
  site, so the iPhone and Android apps get this on deploy, without a new build.
* **Consequences.** As with ADR-087's year-long browser cache, someone who loses access keeps the photos already on
  their device until they sign out; sign-out and a change of person wipe the worker's caches with the rest
  (`clearDeviceData`). Screens drawn offline still show no photos (ADR-048). `photos_from_the_device_test` covers what's kept, that it's
  answered without the server, and the wipe.

## ADR-089 A page for each city: Sault Ste. Marie, Sudbury and Toronto
* **Context.** The owner wants Magpie found by businesses searching with a city's name ("inventory software Sudbury"),
  in search results and in AI answers, starting with Sault Ste. Marie, Sudbury and Toronto. Bunker41 Inc. is in Sault
  Ste. Marie (confirmed by the owner, 2026-12-11), and the owner offers help in person there only. Search engines treat
  pages that differ only by a city's name as doorway pages, and Magpie has no local customers to show yet.
* **Pages.** `/inventory-software/sault-ste-marie`, `/sudbury` and `/toronto` (`Marketing::CITIES`, `home/city`), on
  the public site only (`PUBLIC_SITE`). Each has its own headline, the work that's common there mapped to features
  that exist (parts rooms and tool cribs, no signal at camp, underground or in a basement, vans, several locations),
  the business pages that fit the city, how help works, a "Made in Ontario" strip and its own questions. A test checks
  that no headline, lede, section or question is shared between two cities.
* **Only what's true.** "Made in Sault Ste. Marie, Ontario" (`Marketing::MADE_IN`) on every page. Only the Sault Ste.
  Marie page offers a visit (an email to support with the subject filled in); the others say help is by email from
  Sault Ste. Marie. "Data stored in Canada" appears only when the Privacy Policy says so (`Legal.data_location`).
  Canadian dollars come from the currency guess (`Money.currency_for`). No customers, offices, figures or testimonials;
  local references are streets, highways and areas everyone there knows.
* **Search engines and AI assistants.** Titles near 60 characters lead with "Inventory software" and the city. Each
  page has breadcrumbs, a `FAQPage`, and a `Service` whose `areaServed` is the `City` with its Wikipedia article as
  `sameAs` (so Sault Ste. Marie, Ontario isn't taken for the one in Michigan), its provider Bunker41 with its town, and
  a price of 0 only while the beta runs. The home page's `Organization` now carries the same address. llms.txt gets an
  "In Ontario" section, and its intro says where Magpie is made. The cities are in the sitemap, linked from every
  public page's footer, and each has a link-preview card (`in-<city>`).
* **Not done here.** A Google Business Profile for Bunker41 in Sault Ste. Marie, the strongest signal for local search,
  is the owner's to set up, as is Search Console. More cities are a new entry in `CITIES` with its own content, never
  a copy with the name changed.

## ADR-090 Three more city pages: North Bay, Barrie and Ottawa
* **Context.** The owner asked for pages like ADR-089's for Barrie, North Bay and Ottawa (2026-12-11).
* **Pages.** `/inventory-software/north-bay`, `/barrie` and `/ottawa`, new entries in `Marketing::CITIES` with their
  own content, never a copy with the name changed. North Bay: service trucks on Highways 11 and 17, ordering before
  parts take days to arrive, serial numbers and lots on receiving, lodges around Lake Nipissing with weak signal.
  Barrie: builders and trades in a growing city, tools checked out of the yard, cottage jobs up the 400, shops on
  Dunlop and Bayfield. Ottawa: approvals before spending, test gear checked out in Kanata, a record that can't be
  edited, kitchens in the ByWard Market. ADR-089's test still checks that no two cities share a headline, lede,
  section or question.
* **Only what's true.** Help is by email from Sault Ste. Marie for all three (`Marketing::HELP_BY_EMAIL`, now shared by
  every city but the Soo); the test checks that only the Soo offers a visit. Each page shows screenshots whose
  descriptions match what's in them; the café waste screenshots weren't used because the waste report capture is
  empty and the waste capture shows only the search step.
* **Order.** The Soo first, then along the highways: Sudbury, North Bay, Barrie, Toronto, Ottawa. Footer, sitemap,
  llms.txt and the "Elsewhere in Ontario" links follow `CITIES`.

## ADR-091 One scan path for every scanner; keyboard-mode scanners hardened
* **Context.** The owner asked for universal USB and Bluetooth (HID) scanner support across web, the installed web
  app and both native apps, built so a manufacturer's scanner can be added later as an adapter, without changing the
  native builds now (2026-12-11). Keyboard-mode scanners already worked (`keyboard_scanner_controller`, through the
  scan path of ADR-081 and ADR-083), with fixed rules and gaps: a scan with the cursor in a count line's quantity box
  was typed in and sent as the quantity (a long barcode was refused as over the 1,000,000 a count can be, but a short
  numeric code was saved as the count, and the item wasn't counted); a `/` in a code jumped to Search; Android
  keyboards that send `Unidentified` keys weren't read; scans carried no source, id or time; nothing could be set up or
  tested.
* **One shape, one path.** Every source makes the same event (`lib/scan_events`: `code`, `source`, `symbology`,
  `deviceId`, `mode`, `at`, `id`) and sends it through the existing path (`scanner:external` → `scanner_controller` →
  `scanner:scanned` / `scanner:handed` → each screen's existing handler, or `POST /scan`). No second path. The same
  code twice is two scans; one scan (one `id`) is routed, counted and received once (`firstTime`). Offline saving is
  unchanged: the outbox and idempotency keys already make a replay apply once.
* **Keyboard-mode scanners.** Heard in the capture phase, before the focused field or button. A scan is fast (average
  gap under 45 ms), at least 4 characters, ending in Enter or Tab or a pause; a held key or a modifier is never one.
  With the cursor in a number box, the box is put back and the scan is the page's (or, on a page with no scan mode, a
  toast says what was scanned); in a text box it types, as before. Mid-scan keys don't reach page shortcuts. A page
  with an unsaved form isn't left for a scan.
* **Per device, testable.** Your account → Hand scanner: ending, prefix, suffix, time between characters, shortest
  code, kept in `localStorage`, and a test box that says what a scan came in as and what to change. The scanners on
  screen say "Ready for your hand scanner" once one has scanned on the device.
* **Adapters later.** Zebra, Socket Mobile, IPC, Honeywell, KOAMTAC, Datalogic and Opticon SDKs would be native
  adapters calling `window.MagpieScanner.receive` (or sending `scanner:external`); proprietary code stays out of the
  open-source core. None is built. No native change was needed for keyboard-mode scanners.
* **Safety net in the count boxes** (2026-12-11, after 2.3.8). A scanner too slow to be told from typing still types
  into the box with the cursor. A count box's number isn't saved when it's only digits (4 or more) and is the barcode
  of something on the count, or over 1,000,000, or starts with 0: the box goes back, and a question offers "Count it
  as a scan" and, when it could be a real count, "Save it as the count". Enter never answers it.
* **Not claimed.** No physical scanner had been tried at release; docs/HAND_SCANNERS.md has the checklist. Until a
  row is filled in, nothing says a model works. 2026-12-11: the owner reports a generic Bluetooth scanner works on the
  web and in the iPhone and Android apps, every step of the checklist; the help says that much and no more. USB and
  rugged devices are still untried.

## ADR-092 Pages for what people search before they know a product's name
* **Context.** The owner wants Magpie found by people searching "best inventory software", "inventory count app",
  "inventory management software" and the like (2026-12-11). Those searches are led by review sites, directories and
  "best of" lists, and the site had no page or title using the words people search with: the home page's title was
  "Inventory app for teams with stock in more than one place".
* **Titles.** The home page is "Inventory management software and stock count app", with a description that starts
  "Inventory management software for teams"; its heading keeps the product's own words. Open source is "Free, open
  source inventory software you can self-host".
* **Inventory count app.** `/inventory-count-app` (`Marketing::COUNT_APP`, `home/count_app`) for the job rather than a
  kind of business or a city: the counter, counting together and without signal, what to count, review, and the
  first count building the list, each sentence from the Counting features (`FEATURE_GROUPS`) and the help. Its
  questions say a hand scanner that types works and that a generic Bluetooth scanner has been checked (ADR-091); the
  price answer appears only while the beta runs, and Android is in the browser, not on Google Play.
* **Canada.** `/inventory-software/canada` (`home/canada`): made in Sault Ste. Marie by Bunker41, data stored in Canada
  only when the Privacy Policy says so (`Legal.data_location`), help in person only in Sault Ste. Marie, Canadian
  dollars, open source, no trackers, and links to every city and business page. Its `Service` has `areaServed` the
  `Country` Canada. The footer's cities sentence starts with it.
* **Count sheet.** A guide, "Inventory count sheet" (ADR-085 rules), with a free CSV template at
  `/templates/inventory-count-sheet.csv` whose Counted column is empty; "Doing it in Magpie" says only what the
  counting help says (Printable count sheet and Download CSV under More actions).
* **Wiring.** Both pages are in the sitemap, llms.txt, the footer, the accessibility crawls, and have link-preview
  cards (`inventory-count-app`, `in-canada`, `learn-inventory-count-sheet`).
* **Not done here.** Being listed where those searches lead (Capterra, GetApp, Software Advice, G2, Product Hunt,
  AlternativeTo, open source directories), Google Search Console and Bing Webmaster Tools, and a Google Business
  Profile are the owner's. Reviews come only from real customers. More competitor pages need their own research.
* Amended by ADR-093: the Android app is on Google Play, and the count app page's question says so.

## ADR-093 The App Store and Google Play badges on the public site
* **Context.** The Android app is live on Google Play as of 2026-12-12 (`ca.bunker41.magpie`), beside the iPhone and
  iPad app on the App Store (ADR-055). The public site only linked the App Store from its structured data and
  llms.txt, and said in several places that Android was in the browser, not on Google Play.
* **Decision.** Both stores' own badges ("Download on the App Store", "Get it on Google Play") are under the home
  page's buttons, under the inventory count app page's buttons and in every public page's footer (`home/_store_badges`,
  `Marketing::APP_STORE_URL` and `PLAY_STORE_URL`). They're the stores' artwork as Apple and Google require, unchanged:
  Apple's SVG from its marketing toolbox, Google Play's PNG with only its transparent margin trimmed, both served from
  Magpie (no request to Apple or Google until someone taps one). They're the same height side by side, 40 px (Apple's
  smallest on screen) and 44 px on touch screens, with space around them, and the black versions in both themes (each
  has a grey edge that shows on dark). The public site isn't in the native apps (they use the plainer layout), so
  the badges aren't either.
* **Words that changed with them.** The question "Is there an app to download?" says the App Store for iPhone and
  iPad and Google Play for Android. In the comparison the apps row moves from "Where they're ahead" to Platform, a
  yes for all three, and Sortly's and Trakr's pages no longer list an Android app among where they're ahead. The
  structured data's `operatingSystem` adds Android and `sameAs` the Google Play listing, llms.txt links it, and Help ›
  Devices links both stores and says the store apps sign in to the hosted service, so a copy on your own server is
  used in the browser.
* **Rejected:** buttons drawn in Magpie's style (both stores require their own badge artwork); a badge chosen by the
  visitor's device (a phone shows both anyway, and a computer visitor may be choosing for their staff's phones);
  Apple's Smart App Banner on every public page (it would sit above sign-up on iPhones, and visitors are mostly
  deciding, not installing).

## ADR-094 The apps don't zoom, and the counter's thumbwheel doesn't swipe back
* **Context.** In the apps, dragging the counter's thumbwheel to the right sometimes slid the screen away and went back:
  since iOS 26 a swipe to the right anywhere on a screen goes back, not only from the left edge, and the thumbwheel
  lets sideways drags through to it (`touch-action: pan-y`, so an up-and-down swipe still scrolls). Quick taps on the
  counter's keys sometimes zoomed the screen (a double tap that landed off a key, which has `touch-action:
  manipulation` itself), and a pinch zoomed it like a web page, neither of which an app screen does.
* **Decision.** The apps' pages don't zoom: their viewport adds `maximum-scale=1,user-scalable=no`, which both apps'
  web views honour. Every page, in browsers too, has `touch-action: manipulation`, so a double tap anywhere never
  zooms; a pinch still zooms in browsers and the installed web app, where it's the way to enlarge a page. A
  thumbwheel tells the iPhone app it's on the page (`swipe-back` bridge component, docs/NATIVE.md), and that screen
  turns off the swipe from anywhere; the swipe from the left edge and the back button still go back.
* **Accessibility.** The apps' web content uses fixed pixel sizes and doesn't follow Dynamic Type or Android font
  scaling (docs/ACCESSIBILITY.md §4), so the pinch was one way to enlarge it. The systems' own zoom (iOS Zoom,
  Android magnification) still works. Following the system text size in the apps is the better fix and stays open.
* **Rejected:** turning the swipe from anywhere off on every screen (it's how iOS goes back now, and only the
  thumbwheel fights it); turning it off on count pages by address (the counter is on other screens too, and the page
  knows when it has one); turning off zoom in browsers too (axe's `meta-viewport` rule, and WCAG 1.4.4).

## ADR-095 Open source in the words search engines and AI assistants read
* **Context.** Searches for open source inventory software lead to lists (SourceForge's directory, review sites'
  "best open source inventory" articles, awesome-selfhosted) naming InvenTree, Odoo, ERPNext, Snipe-IT and others.
  Magpie's pages said "open source" in their text, but not in the words those searches use: the home page was titled
  for "inventory management software" and "stock count app" (ADR-092), and the open source page for "free" and
  "self-host". llms.txt still said the app was for iPhone and iPad only. The repository had no topics, and none of
  its tags had a GitHub Release, which directories of self-hosted software look for.
* **Decision.** The home page is titled "Open source inventory management software" (the count app page has kept
  "inventory count app" since ADR-092), and the open source page "Self-hosted, open source inventory system", so
  the two don't compete for one search. The open source page's heading and first sentence say what Magpie is in
  those words, and it has questions with answers (FAQPage structured data): what the licence allows, installing
  it, what a copy of your own includes (the store apps sign in to the hosted service only), what it's for, and the
  price. llms.txt opens the same way and names Android. The README opens with the same sentence, a screenshot and
  the store links. The repository has topics, and every version has a GitHub Release made from its CHANGELOG.md
  entry (`script/release_notes.rb`, docs/RELEASING.md).
* **Not done here.** A fair comparison with other open source inventory software needs its own research. Search
  Console, Bing Webmaster Tools and the directories (SourceForge, AlternativeTo, OpenAlternative, Product Hunt) are
  the owner's (ADR-092); awesome-selfhosted takes a project once its first release is four months old (v1.0.0 was
  tagged 2026-11-30).

## ADR-096 Open source inventory software compared
* **Context.** People choosing open source inventory software search for lists, and those lists name InvenTree,
  Odoo, ERPNext, Snipe-IT, HomeBox and OpenBoxes (ADR-095). Each is built for something else: parts, a whole
  business, IT equipment, a home, medical supplies. Nothing on the site set Magpie beside them.
* **Decision.** `/open-source-inventory-software` (Marketing::OPEN_SOURCE_COMPARISON) says what each one is for, then
  compares them on running it (licence, hosting by its makers, Docker) and on phones and counting (store apps, stock
  counts, counting with no connection, a phone's camera, several places). The answers are the same four as /compare
  (ADR-036): yes, partly and no only where the project's own site, documentation, README or store listing says so;
  otherwise "not in their public documentation". Odoo is Odoo Community, its open source edition; where only
  Enterprise has something, the note says so. Where a project's pages disagree, its README and documentation win.
  Every page read is listed on the page with the date (2026-12-14), and the page asks for corrections by email. No
  prices: theirs change by region and offer, and each links to its own.
* Linked from the open source page, the footer, the sitemap and llms.txt; it shares the open source page's link
  preview. Rechecking means reading the listed pages again and changing `OPEN_SOURCE_COMPARED_ON`.

## ADR-097 Founding sponsors
* **Context.** Magpie is open source and free to run, and the hosted service is free during the beta. Paying the
  people who build and maintain it, testing on real hardware, and the servers behind it need money that doesn't come
  from locking features away. Hardware makers, platforms and technology companies have reasons to want open inventory
  software to grow, and nothing on the site asked them.
* **Decision.** `/sponsors` (public site only) is a corporate sponsorship program, not a donation appeal, an
  investment or a checkout. Four yearly levels in Canadian dollars (Sponsorship::TIERS: Community Sponsor $1,000,
  Supporting Partner $5,000, Technology Partner $10,000, Founding Patron $25,000), each including the one before,
  and custom partnerships for larger, multi-year, equipment or infrastructure support. The page says plainly that
  sponsorship gives no equity, ownership, exclusivity or control over technical direction; that integration work is
  agreed in writing and isn't guaranteed; that Bunker41 Inc. administers the money; and that there's no foundation or
  charity, so it isn't a charitable donation. It's set up so it could move to an independent foundation later.
* **Today and planned are never mixed.** "More than an inventory application" (Sponsorship::CAPABILITIES) puts what
  the product does now beside what's planned; the roadmap (Sponsorship::ROADMAP) is the next twelve months by theme,
  without dates, each item marked "Planned" or "Groundwork in place". Every "today" is in the product or its docs,
  every "planned" is in REMAINING_WORK, and hardware is only said to work once tried on a real device (so far one
  generic Bluetooth scanner, docs/HAND_SCANNERS.md). Offline counting is listed as done, not as future work.
* **The inquiry form** (SponsorshipInquiry) is emailed to the support address with the sender as Reply-To, like Send
  feedback (ADR-037), and isn't stored. Nothing is emailed to the address typed in: a public form mustn't be a way to
  email strangers. Spam: a field people can't see, a signed time the form was shown (sent within 3 seconds, it's a
  bot; open over a day, it's shown again to check), and 5 inquiries an hour per address. Bots are shown the thank-you
  page, so they don't adapt. Mistakes are listed above the form with focus there, each linking to (and focusing) its
  field, and said again under the field. The Privacy Policy names the inquiries.
* **Sponsors** are listed only from `config/sponsors.yml`, once an agreement is signed and the sponsor has agreed to
  how it's named; the list starts empty and the page shows no placeholders. `sponsors/_wall` shows them by level,
  highest first, linking with `rel="sponsored"`.
* Linked from the menu, the footer, a line on the home page's open source section, the sitemap, llms.txt, the README
  and GitHub's Sponsor button (`.github/FUNDING.yml`). Its own link preview (the `sponsors` share card).

## ADR-098 Getting-started emails
* **Context.** People sign up, set up an organization, and some stop before anything is in it: no items, an import
  that didn't finish, items but never a count. Magpie only emailed about accounts, security, invitations, purchase
  orders and the alerts people chose, so nobody heard that they were stuck, and they heard nothing either.
* **Decision.** A few check-ins in an organization's first month (CheckIns::Plan), the most useful first: an items
  import that stopped or was left before the last step a day ago (to whoever started it); nothing in it after 2 days;
  items but no count started after 7 days; and nothing set up, nobody else asked to help and nobody back for 7 days,
  which is the last ("did it fit?"). The others go to its owners. Each goes once to each person, no more than one a
  week (CheckInEmail keeps what went), at 10 in the morning in their time zone (the hourly CheckInsJob), and is
  checked again just before it goes, so nothing is sent once the thing is done. Never to the demo or sample
  workspaces, unconfirmed addresses, the team's own accounts, or an organization being deleted.
* **Invitations**, at any age: one reminder to the person invited, 3 days in, while a day is left. It carries a
  second link (`reminder_token_digest`), so the first email's link still works. When invitations run out unanswered,
  whoever sent them hears once, in one email, unless the person has joined or been invited again since.
* **Written like a person.** Plain and short, signed by `CHECK_IN_SIGNATURE` (a person's name, or "The Magpie team"),
  with Reply-To the support address, where someone reads and answers. They say what's useful (the import sources, a
  count's review before stock changes, counting without a signal) and never the technical reason an import failed.
* **Turning them off.** Each says why it came and links to turning them off, without signing in (a signed link,
  `/emails/getting-started/:token`); mail apps get the same link as a one-click unsubscribe (`List-Unsubscribe`,
  RFC 8058). The switch is for the account (`preferences.check_ins`), also on Notification settings. Account and
  security emails, alerts and digests are separate. The foot of each names the company and, with
  `BRAND_MAILING_ADDRESS`, its mailing address, which Canada's anti-spam law expects. The Privacy Policy says they're
  sent and how to stop them.
* **The team's summary.** Each morning (8am Toronto) the support address gets the organizations in their first month,
  newest first, with their owners, business type and how far each has got (items, imports, counts, people, when
  last opened), and the check-ins that went out: so someone can write personally to whoever is stuck. None is sent
  on a day with nothing to say.
* What went out (`check_in_emails`) is a delivery log, like notifications, so it isn't in an organization's export;
  the reminder link's digest isn't either.
* **Only on the hosted service** (`CHECK_IN_EMAILS=1`). A copy on your own server never sends them: the emails are
  about Magpie's own service and its support address.
* **Not yet.** Asking people who've used it for a month what they'd change, a note when an active organization goes
  quiet, and a monthly summary for owners: once there are people a month in.

## Reversible product assumptions
| Assumption | Default | Where to change |
|---|---|---|
| Negative stock | Not allowed | Org setting `allow_negative_stock` |
| Adjustment approvals | Off; when on, every change waits unless a limit is set | Org settings `require_adjustment_approval`, `adjustment_approval_threshold` (units), `adjustment_approval_value_threshold` (money) |
| Approval limits (ADR-079) | Over either limit waits; an item with no cost waits under a money limit alone (units decide when both are set) | `Inventory::AdjustmentApproval.over_limit?` |
| PO approvals | Off; when on, threshold optional, compared with the order's total (tax and shipping in, discount out) | Org settings `po_approval_threshold` |
| Self-approval | Not allowed | `allow_self_approval` |
| How long Undo is offered (ADR-076) | 30 seconds, to the person who made the change | `Inventory::Undo::WINDOW` (and the toast's `data-undo-seconds-value`) |
| When a typed count is asked about | 5 or more off what was expected, and 3 times as many or a third as many; flagged on review for blind counts | `Counts::FarOff`, `count_session_controller.js` (`FAR_GAP`, `FAR_RATIO`) |
| Put-away after receiving | Offered on the order for 14 days, when a line has a usual place (where most of it is, else where it went last) | `Purchasing::PutAway::RECENT` |
| What counts as on order (ADR-074) | Open orders from draft to partly received | `Purchasing::OnOrder::OPEN_STATUSES` |
| How far back usage counts, and how fast it fades (ADR-078) | The last 90 days; each use counts half as much every 28 days | `Inventory::Forecast::WINDOW_DAYS`, `HALF_LIFE_DAYS` |
| Enough history for a rate (ADR-078) | 14 days and 3 uses | `Inventory::Forecast::MIN_HISTORY_DAYS`, `MIN_USES` |
| Suggested minimum and reorder amount (ADR-078) | Use over the lead time plus 7 days to spare; 4 weeks' use to reorder, in whole packs | `Inventory::Forecast::SAFETY_DAYS`, `REORDER_DAYS` |
| Lead time with none typed or learned (ADR-078) | 7 days | `Inventory::Forecast::DEFAULT_LEAD_DAYS` |
| When a minimum is suggested again (ADR-078) | Under half or over twice the suggestion, and 2 or more off; lowering ones start unticked | `Inventory::Forecast::STALE_RATIO`, `STALE_GAP`; `minimum_suggestions/index` |
| Learned lead times (ADR-078) | The middle of the last 10 orders, once 3 have arrived | `Purchasing::LeadTimes::RECENT`, `MIN_ORDERS` |
| Seasonality (ADR-078) | Said with a year of history, when the coming 4 weeks last year used 2× the recent rate or more | `Inventory::Forecast::SEASON_DAYS`, `SEASON_RATIO` |
| When usage rates are worked out (ADR-078) | Every night at 5am UTC, and for the items a use or reversal touches | `config/recurring.yml` (`usage_rates`), `config/initializers/ledger_subscribers.rb` |
| Dismissed alerts (ADR-079) | Stay dismissed while the condition lasts; back when worse or when it happens again; carried over when it gets better | `Alerts::Evaluator::Batch#open` (`carry_from`) |
| Alert summaries (ADR-079) | Every 10 minutes, one line per kind; held overnight only if the organization turns quiet hours on (9 pm to 7 am to start with) | `config/recurring.yml` (`alert_summary`); `Organization::SETTINGS` (`alert_quiet_hours`, `alert_quiet_from`, `alert_quiet_until`) |
| Who hears about an alert (ADR-079) | Up to 25 people who manage stock or orders (or who count, for a count nobody was assigned); a check-out's holder, who checked it out and up to 10 who manage check-outs | `Alerts::Summary::Recipients` |
| Counts often off (ADR-079) | Items: 3 of the last 4 counts, or 2 worth 250 or more; places: a third of lines, 3 at least; counts in the last year | `Counts::OftenOff` constants |
| Modules for new organizations | Lots (warehouse, café, restaurant, salon & spa) / serials (tools & equipment) / check-outs (trades, construction) | `Organization::STARTER_FEATURES`; Settings › Features |
| Job reference on Use stock and Update stock | Trades, construction, auto repair, facilities (or when one is already there) | `Organization#job_references?` |
| Recent places and today's job reference (ADR-075) | 5 places from the last 30 days; the job reference until the organization's day ends | `StockHabits::RECENT_PLACES`, `RECENT_DAYS` |
| Example places at setup | On unless turned off, inside a place named after the business (ADR-072) | `organizations/new`, `Organizations::Presets.starting_places` |
| A new organization's currency | From the device's time zone, else its language (America/Toronto: CAD), else USD | `Money.currency_for`, `currency_guess_controller.js` |
| A person's usual amount on Use and Damaged or lost (ADR-080) | Most common of their last 10 in 90 days; shown when not 1 | `StockHabits::USUAL_LAST`, `USUAL_DAYS` |
| Who's offered on Check out (ADR-080) | Up to 3 who borrowed the tool most in 180 days, never yourself; 500 tools on the device | `Checkouts::UsualHolders::LIMIT`, `DAYS`, `OFFLINE_ITEMS` |
| Kit suggestions (ADR-080) | Items on the same job reference and day, 3 or more jobs in 90 days, up to 8 items; 3 on Kits; turned down for everyone | `Kits::Suggestions::MIN_JOBS`, `DAYS`, `MAX_ITEMS`; `KitsController::SUGGESTIONS` |
| Search ranks what you used (ADR-080) | Your changes in the last 30 days, within each kind of match | `StockHabits::RECENT_DAYS`, `Items::Search#ranked` |
| How much the shopping list buys (ADR-080) | Usually reorder, else 4 weeks' use where there's enough history (ADR-078), or back above the minimum in whole units if that's more | `ShoppingList#amount` |
| The Scan page's tape (ADR-081) | The last answer and the 3 before it; the server gets 5 s before the device's copy answers | `lookup_scanner_controller.js` (`KEEP`, `SERVER_WAIT_MS`) |
| Invite links (ADR-077) | 7 days, 10 people; 1, 7 or 30 days and 1 to 50 people to choose from | `InviteLink::EXPIRY_CHOICES`, `USES_CHOICES` |
| Waiting notice on a queued import | After 2 minutes without starting | `Import::WAITING_NOTICE_AFTER` |
| Import: sleeves, cases and boxes with a count | Counted one by one, with the container as a pack (a checkbox turns it off) | `Imports::Units`, import option `packs_from_units` |
| Import: places the file names that don't exist | Inside the site of **Put quantities in**, or the only site; vans, stores, warehouses, buildings and job sites beside it | `Imports::LocationResolver` (`OWN_PLACE_KINDS`) |
| Home's setup checklist | Places, items or import, invite, labels, until each is done or skipped (for the whole organization) | `Dashboard::SetupSteps` |
| Where a count opens | The place this person last counted at, in this count or the five before it | `StockCountsController#last_counted_place` |
| Crew screens | Built-in Crew role only; business types with frontline staff invite as Crew | Settings › Roles; `Organizations::Presets` (`invite_crew`) |
| Crew Home buttons | The business type's set, less the jobs someone can't do (ADR-067) | `Organizations::Presets` (`crew_jobs`) |
| Variants made at once | Up to 200 per product, 3 options | `ItemGroup::MAX_VARIANTS`, `MAX_OPTIONS` |
| Places added at once (Adding several, ranges spelled out) | Up to 200 | `Locations::NameList::MAX` |
| How alike a name must be to be offered under "Did you mean" | pg_trgm word similarity 0.5 | `Items::Search::NEAREST` |
| Blind counts | On for new counts while anyone uses crew screens | `Organization#crew_in_use?`; the count form |
| How the count screen starts | One item at a time on touch screens, which remember the choice; the list on computers, every time (receiving the same) | `count_session_controller.js` (`setupMode`), `walk_controller.js` |
| The tally clicker's click sound | Off until turned on; each device remembers it (the haptic is always on) | `count_session_controller.js` (`soundOn`) |
| "Use these first" on crew Home | Lots expiring within 3 days | `Crew::Today::USE_FIRST_DAYS` |
| Inactive stock (Stock usage and inactive inventory › Inactive) | No movement in 90 days; count adjustments and corrections don't count | `Reports::InactiveStock::DEFAULT_DAYS`; any number of days, or only usage, on the report |
| "Not counted lately" / count freshness on the dashboard | 90 days (buckets 7 / 30 / 90 / over 90 / never) | `Counts::Freshness::STALE_DAYS` and `BUCKETS`; any number of days on the new-count form |
| Over-receiving POs | Not allowed | `allow_over_receipt` |
| Unitless items | Whole numbers | Assign a unit with decimals |
| Location-restricted members | See whole catalog, but stock & actions only at permitted locations | `Membership#can?` |
| Pricing/plans | No prices invented; plans are config (`config/plans.yml`) | Billing owner |
| Brand | Magpie Inventory: supplied logo and app icon, traced to SVG; palette from the icon | `app/assets/images/brand`, `config/brand.yml` / `BRAND_*` env |
