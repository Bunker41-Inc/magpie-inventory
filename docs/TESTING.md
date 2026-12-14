# Testing

> Status: living document. Last run 2026-12-14.

## 1. Definition of done

A feature is **done** only when:

1. It is reachable in the UI (or API) with no placeholder buttons.
2. Permissions are enforced server-side (controller *and* domain operation for stock).
3. Tenant isolation holds (foreign ids → 404, never another tenant's data).
4. Automated tests cover the happy path and the important failure paths, and they pass.
5. Any stock effect goes through `Inventory::Ledger` and `bin/rails inventory:verify` stays clean.

Partial work is marked ◐ with the gap written in the row.

## 2. Commands

```sh
bin/rails test                 # unit + integration (parallel)
bin/rails test:system          # Capybara + headless Chrome (one at a time)
bin/rubocop                    # style
bin/brakeman --no-pager        # static security analysis
bin/bundler-audit              # vulnerable gems
bin/importmap audit            # vulnerable JS pins
bin/rails inventory:verify     # rebuild balances from the ledger (ORG=slug for one org)
ruby script/benchmark.rb       # performance benchmark (creates a 100k-item org; dev DB only)
```

CI (`.github/workflows/ci.yml`) runs the tests, system tests, RuboCop, Brakeman, bundler-audit and importmap audit.
The system tests are spread over four parallel jobs ("system-test 1 of 4" and so on), each still one browser at a
time. `script/system_test_shard.rb` gives each file to one job, balanced by the seconds in
`.github/system-test-timings.json`. A new file counts as the median until the timings are recorded again:
`bin/rails test test/system -v > run.log && ruby script/system_test_shard.rb --record run.log`. The `system-test`
check that merging requires passes when all four do.

Native apps:

```sh
# iOS (Xcode 27, iPhone simulator)
cd native/ios && xcodegen generate && xcodebuild -scheme Magpie \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
# Android (JDK 21, Android SDK 36)
cd native/android && ./gradlew testDebugUnitTest assembleDebug
```

## 3. Latest results (2026-12-14)

| Suite | Result |
|---|---|
| `bin/rails test` | **898 runs, 13304 assertions, 0 failures, 0 errors** (CI, develop `609915a`) |
| `bin/rails test:system` | **188 runs, 1483 assertions, 0 failures on CI**, split across four machines by recorded timings (`script/system_test_shard.rb`); includes the accessibility audit. One browser at a time: `ApplicationSystemTestCase` sets `parallelize(workers: 1)`, since past 50 tests Rails would start ten Chromes at once. Chrome 158 + Capybara 3.40 need the storage-reset workaround in `test/application_system_test_case.rb` |
| RuboCop | 652 files, no offenses |
| Brakeman 8.1.1 | 0 warnings (3 reviewed false positives in `config/brakeman.ignore`) on Ruby 3.4.13 |
| bundler-audit | No vulnerabilities (Puma 8.1.4) |
| `inventory:verify` (dev DB: 12 organizations, the largest with 30,000 items) | All ledgers consistent |
| iOS (`xcodebuild test`) | TEST SUCCEEDED, 70 tests, 0 failures |
| Android (`testDebugUnitTest assembleDebug`) | 66 tests, 0 failures; debug APK builds |
| Production image (2026-11-25; production has run the image since 2026-12-01) | Built `linux/amd64`; booted on an empty database (migrations ran, seeds skipped); sign-up, organization setup, item form, favorites, ledger post + idempotent replay, append-only trigger, Solid Queue jobs and Devise email rendering all checked |

## 4. What the suites cover

| File | Focus |
|---|---|
| `models/inventory/ledger_test.rb` (25) | Ledger invariants: atomic transaction + movements + balances, insufficient stock, negative-stock opt-in, idempotency replay/conflict/per-org scope, set mode, stale expected quantity, transfers, rollback, cross-tenant items/locations/actors, permissions incl. location restrictions, decimals, floats refused, lots, serial units, archived items, append-only trigger, balances = Σ movements |
| `models/offline_catalog_test.rb` (6) | What a device keeps offline: every item, place, category and level of a small business a page at a time, then only what changed (a barcode counts as a change to its item; archived items as tombstones); rows sharing a timestamp across a page boundary; nothing repeats once caught up; someone limited to one store keeps its items and places, and an item stocked there later arrives; starting again when the scope changes; places' minimums, and a removed one forgotten |
| `integration/offline_item_edits_test.rb` (4) | Items added offline (barcodes, category, unit, starting stock) and moved before reaching the server, applied once; an edit applying what nobody touched and returning a clash for the name; the same change isn't a clash, a taken barcode is; viewers refused |
| `integration/offline_mutations_test.rb` (7) | Changes sent from the web app with the session: a move and a use with a job reference, each with its lot, applied once however often sent; a use queued with a `job_id` before jobs were removed applied without it; a new lot received with its expiry; a refused move with its reason; a delivery received once, and over-receiving returned for a person; picks queued before pick lists were removed refused, and what follows them applied (ADR-071); checking out to someone new and back, once each, the new person kept only if it works; another organization refused |
| `integration/offline_catalog_endpoint_test.rb` (1) | The endpoint: the member's own organization only, never cached |
| `models/inventory/ledger_concurrency_test.rb` (3) | Real multi-connection threads: no oversell, no lost update, one idempotency key → one transaction |
| `models/counts/found_codes_test.rb` (5) | First count with an empty catalog end to end, linking to existing items (difference left for review), codes without a place, once-only handling, naming during review, permissions, serial/lot refusal, dismiss, voided counts |
| `models/counts/count_results_test.rb` (3) | Recorded accuracy (tolerance, kept book), lines adjusted and net/gross value incl. uncounted-zero policy, backfill agreement, "not counted lately" scope |
| `models/counts/counting_test.rb` (16) | Snapshot, entries (add/set/duplicate), scans, unknown codes, out-of-place items, blind/assigned, scenarios D & E, mid-count movement decision, uncounted policy, approvals, void, device clock skew, serial reconciliation |
| `models/workflows_test.rb` (9) | Scenario G (serialized tool checkout), partial returns/losses, scenario H (PO approval + two shipments), reorder suggestions, alerts dedupe + preferences (push alone notifies once push is set up, never by email), job references on the ledger (tidied, 60 characters, part of a retry's fingerprint); a check-out needs a person |
| `models/tracked_stock_workflows_test.rb` (4) | ADR-030: receiving serial numbers (count, duplicates, already in stock, returning cores, replay) and lots with expiry dates |
| `models/adjustment_approval_test.rb` (18) | Approval workflow: off by default, who waits, threshold, idempotent submission, approve once with attribution/link/notifications, set requests apply the recorded difference, stale set refused, self-approval rule, location-limited reviewers, reject/withdraw, approval failing on vanished stock, early validation, serial + lot requests, new-item starting stock, webhook, item deletion, bulk approval (oldest first, partial failure, one notification per requester, location limits) |
| `models/scheduled_work_test.rb` (2) | `RecurringCountsJob` (cycle selection, schedule advance, once per day), `DailyAlertsJob` (expiry, maintenance, overdue counts, dedupe) |
| `models/barcodes_test.rb` (7) | Code 128 encoder vectors, GTIN/UPC-E normalization, label PDFs for every template, non-Latin text |
| `models/architecture_test.rb` (3) | Static guards: only the ledger writes stock; controllers/channels scope tenant lookups; every ERB template compiles |
| `models/full_export_test.rb` (3) | Export everything follows the role: no Cost column without permission to see costs (price still shows), and someone kept to one place gets only that place's stock, minimums, places and history |
| `models/imports/number_text_test.rb` (1) | Import numbers: commas between thousands dropped, decimal commas read as decimals, currency signs ignored |
| `models/help_article_test.rb` (9) | The guides (ADR-039): every guide in a known chapter with a summary, 3–5 "you'll know" points, sections and no repeated positions; every chapter has guides; links go to guides and sections that exist; every screenshot captured light and dark, used once, none left over; search ranks title matches first and needs every word; the brand's name replaces Magpie; Markdown escapes HTML and keeps only safe links; numbered sections with unique ids and a table of contents; lists after their sentence, numbered steps, joined lines; callouts, tables, screenshot names that can't point elsewhere, and links kept inside an organization |
| `integration/help_test.rb` (6) | The guides' pages: every chapter and guide on the front page with the first three as a path, search results best first with the words marked (and escaped when nothing matches), a guide's breadcrumb, "you'll know" box, numbered sections, contents, current guide in the sidebar and previous/next, framed screenshots with a dark source, size and caption, no neighbour past either end, unknown guides not found, and inside an organization the app's layout with links that stay in it |
| `mailers/mail_delivery_test.rb` (5) | Every email (Devise, invitations, notifications, deletion) renders and is delivered, including through the background job |
| `integration/catalog_test.rb` (20) | Item create/edit/validation, SKU + barcode uniqueness per org, duplication, archive/restore/delete rules, bulk edit (foreign ids ignored), filters, favorites (HTML + Turbo Stream), custom fields, units, photo validation, location tree rules, view preference; a vendor set on many items from the bulk bar, never another organization's; archived vendors listed apart and restored by people who manage purchasing; category tiles with the open one marked; categories made inside each other, moved, filed on items and deleted only once empty |
| `integration/invitation_acceptance_test.rb` (4) | Accepting invitations: new account, signed in with the invited email, signed in with another email (warned before and after), unknown token |
| `integration/found_codes_test.rb` (3) | New codes panel on the counting screen and as a frame, naming counts the scans, counting-only people can't name, other organizations get 404, plan limits come back as messages |
| `integration/dashboard_counting_test.rb` (3) | Counting card (under way, last count with accuracy, not counted lately with "Count these", next scheduled), Continue counting, counters without manager actions; the magpie's line with its gist on label tape (all stocked, low or out, a count under way) |
| `integration/adjustment_requests_test.rb` (13) | Approval UI end to end (form notice, item page, nav, approve, transaction link), a use's job reference kept through approval, double submit, reject/withdraw, visibility and permissions (other members, viewers, other orgs), API 202 + replay, offline sync pending once, new-item starting stock, settings, nav count, Approve selected (checkboxes, now → after, partial failure alert, members/other orgs/other locations refused, own requests disabled, empty and over-limit selections) |
| `integration/stock_flow_test.rb` (9) | Starting stock, scenario B, double submit, stale set quantity, insufficient stock, reversal, page rendering, scan endpoint |
| `integration/pick_list_history_test.rb` (6) | ADR-071: a pick list's stock change from before they were removed (a "pick" transaction whose PickList source is gone) reads as Picked in Activity and its page, the item's history, the movements and usage reports and their downloads, and the full export; it can be reversed; the audit log names the deleted list |
| `integration/stock_counts_flow_test.rb` (9) | Count UI end to end, a category count with the categories inside it, recount, cross-tenant entries, assignment visibility, schedules, offline-cacheable marking, what the offline snapshot carries of each line |
| `integration/count_finish_test.rb` (8) | One at a time on the count page (for counters; crew start with it); the finish screen (counted, minutes, differences in plain words, hidden from a blind count's counter); `count.submit` applied once from either queue, an entry already saved answered after counting closed, a cancelled count a conflict; Done counting twice finishes once |
| `integration/magpie_voice_test.rb` (3) | The magpie's voice: the offline banner's two lines (no signal, weak signal) and the mark screens drawn offline borrow; the offline page with the magpie and nothing personal; key empty states with the magpie |
| `integration/tenant_isolation_test.rb` (9) | Scenario I: pages, guessed ids, forged ids in stock operations and catalog fields, barcode/label lookups, attachments, blob routes, search |
| `integration/authorization_test.rb` (6) | Viewer/member limits, escalation guards, custom role limits, location restrictions, suspended members |
| `integration/settings_roles_test.rb` (3) | Settings › Roles (ADR-067): the built-in roles first, your own roles under Advanced (closed until there are some) with every permission to tick; a built-in role's crew switch without buttons to choose; the invitation offering roles in plain words |
| `integration/api_test.rb` (15) | Token auth & revocation, scopes, the widgets' summary (Home's stock health, out then low, `read` scope), pagination, idempotent adjustments/transfers, tenant scoping, blind counting via API, offline mutations (apply once, conflicts, no last-write-wins), sync feed, native device token, path configuration, association files |
| `integration/reports_test.rb` (16) | Every report and view in CSV/XLSX/PDF, every report listed, filters, cost visibility, export permissions, saved reports (in their view, and background exports keeping it), full export, formula-injection neutralization; views as a switch keeping shared filters; old report addresses gone; the audit log and user activity in Settings › Security & audit with who, what changed and from where, by area, marking support staff, for people with audit permission only (ADR-069); the inactive view |
| `models/reports_consolidation_test.rb` (4) | ADR-069: every view that replaced a report gives the rows, counts, totals and period notes the old report gave (recorded before they were folded); downloads of a view; the inactive view and its days; the migration of saved views and exports |
| `integration/imports_test.rb` (6) | Sortly-style export auto-mapped, validated, imported once with totals checked; update vs. skip; XLSX + template; viewer blocked; a Category or Folder column as a path of categories; managers reach Import from Settings, which opens on the first section they can use, and viewers get no Settings |
| `integration/billing_test.rb` (6) | Billing page without Stripe, plan limits, feature gating, signed + deduplicated Stripe webhooks, ownership transfer, deletion schedule + purge |
| `integration/webhooks_test.rb` (5) | SSRF protection, signed deliveries, API token management, permissions, API docs |
| `integration/sessions_test.rb`, `two_factor_test.rb`, `onboarding_flow_test.rb`, `security_headers_test.rb`, `labels_test.rb`, `workflow_pages_test.rb`, `html_structure_test.rb` | Sessions/devices, TOTP + backup codes, sign-up → org, CSP/permissions policy/log filtering/Action Cable, labels (items need the item permission, places the location one; the last label size is remembered), workflow screens (lot-tracked check-outs from the first lot to expire and back to it), no nested forms |
| `channels/tenant_streams_channel_test.rb` (4) | Turbo Stream subscriptions require active membership; forged/stale stream names rejected |
| `system/first_run_test.rb` | Scenario A in a real browser |
| `system/offline_checkouts_test.rb` (1) | With no connection: a drill checked out to a contact and a ladder checked in from its kept check-in page, then applied once |
| `system/offline_deliveries_test.rb` (1) | With no connection: an order checked in from *Delivery arrived*, waiting on the device and counted in what it shows, then received once |
| `system/offline_item_edits_test.rb` (2) | With no connection: an item added with a barcode and starting stock, opened and moved on the device, reaching Magpie once; an edit whose name clashes with someone else's rename, its minimum applied and the clash shown on *Waiting to send* |
| `system/offline_stock_test.rb` (4) | With no connection: a move, a write-off found by barcode and a "Set to" saved on the device, counted in what the item's page shows and on *Waiting to send*, then reaching the server once with the banner gone; a move the server refuses listed with why until cleared; using stock with a job reference and bringing some back; restocking a van to its minimums |
| `system/weak_signal_test.rb` (2) | On a weak signal (the server slow over pages): an item's page the device keeps shown from it within a few seconds, and from the server once it's quick again; a page it doesn't keep waits for the server instead of showing the offline page |
| `system/offline_items_test.rb` (2) | With no connection: an item's page nobody opened, the items list, a search by barcode and an item from it, drawn from what the device keeps; the offline page's link to them; a rename online reaching the device on the next sync |
| `system/offline_counting_test.rb` (9) | With the network and the server cut off: a count tapped into opens again offline and what's counted syncs within seconds of reconnecting; a hand scanner's scans counted on the device and each sent once; the offline page lists stored counts; a count reopened offline shows what was counted before; every tab, place, search and line past the first 100 drawn on the device, with entries still waiting; a tap answered from the device without loading the page again (as the native apps need); the camera's barcode reader kept for offline scanning; a finished count not kept; finishing offline kept through a reload and sent after the entries, once |
| `system/counting_test.rb` (7) | Counting by typing and by a keyboard-wedge scanner through completion; first stocktake with no items (repeated hardware scans, naming a code in the live panel, completion posts stock); counting in packs and a purchase order line taking the ordering pack; an entry refused after counting finished, listed with its reason on the count and its review until cleared from the device; one item at a time on the tally clicker (+1, packs, ±10, the click sound, Back, typing, skip, None here, the end of the list, back to the list) through the finish screen |
| `system/count_scan_head_test.rb` (4) | The counter's scanner head (ADR-070) with a stand-in for the app's camera: opening it tells the app where the window is; one pull reads one code, counted and saved at once, the counter moving to its item and the tape showing it saved; Undo on the tape takes it back and returns to the item before; the same code twice counts twice; a code not in the count goes amber and is kept; a pull that reads nothing says so; the app's × closes it; with no place chosen a scan counts the item wherever it is; the Scan button pulls the trigger instead of opening the full-screen scanner; with it open, the camera, SCAN and Next fit an iPhone SE's web view (375 × 554) |
| `integration/notification_digests_test.rb` (5) | Daily, weekly and monthly summaries on the organization's days, each notification emailed once, only the kinds ticked for Email |
| `integration/guide_loose_ends_test.rb` (10) | ADR-041's later fixes: times in the person's own time zone; the Scan shortcut, through sign-in; hand scans on Scan an item, waste, use and receiving; a lot found while counting (asked for, an existing one in any case, a new one with its expiry, stock at completion), over the API too and only where the counter can count; archived places listed and restored; no required checkboxes; serials Not in stock; the Type hint |
| `system/sign_out_test.rb` (3) | Signing out from the account page; signing out while another tab holds the device's offline data open, then again after signing back in (it did nothing, 1.9.1); a tab running an older copy that never lets go: Sign out asks, then goes ahead |
| `system/one_at_a_time_test.rb` (3) | At phone width, one line at a time with the tally clicker while receiving: +1 and typing fill the receipt's boxes, Enter in the typing box doesn't send it, then Add to stock as before; a drag of the thumbwheel counts, the end lists what's still to do, and the choice is remembered on a touch screen. A computer opens on the list every time |
| `system/hand_scanners_test.rb` (15) | Keyboard-mode scanners (ADR-091): Enter and Tab endings, leading zeros and symbols kept (a `/` doesn't jump to Search), five quick scans count five and one scan id sent twice counts once, slow typing and a held key aren't scans, a scan in a count line's quantity box counts the scanned item and leaves the box's number (no barcode saved as a quantity), Android `Unidentified` keys read from `beforeinput`, a text box is typed into, an unknown code kept to name, a number box on a page with no scans says so, a form with unsaved changes isn't left, one scan counts once after Turbo navigation, the device's settings (slower scanner, prefix and suffix, ending with a pause), and the scanner test on Your account; a barcode typed slowly into a count box (list or one at a time) isn't saved as the count and can be counted as a scan, a short code that could be a count is saved when asked to, and ordinary big numbers aren't asked about. Physical scanners: docs/HAND_SCANNERS.md |
| `system/lots_and_hand_scans_test.rb` (2) | Which lot? after a scan (choose one, or Escape and nothing waits on the device), Another lot here with a new lot and its expiry; hand scans on receiving go into the serial number box used last and never leave the page |
| `system/accessibility*_test.rb` (10, in four files so the parallel jobs share them; the audit is in `accessibility_test_case.rb`) | axe-core WCAG 2.2 AA + best practices on every page type reached by crawling links (272 desktop/light, 259 at 320 px/dark with a reflow check, 110 as a crew member at 320 px, every help guide among them; the new Use stock, kits, restock, product grid, sales import (a Sales or usage import's page) and write-off screens are crawled too; the demo site's sign-in at desktop and 320 px; the demo account's sign-in box, banner and settings at desktop and 320 px in dark mode; the public site at 320 px in dark mode; with `BETA=1`, the beta strip and label, `/beta`, the Terms, the Privacy Policy and "Send feedback" with an error, at desktop and 320 px dark), signed-out pages including every guide and a search, error/dialog/menu states, keyboard focus and announcements. Details: ACCESSIBILITY.md |
| `integration/ux_audit_test.rb` (12) | UX audit fixes: item picker search (untracked filter), Count this item for any item, low-or-out filter, browser time zones kept, help headings, paging arrays, moving the chosen lot, serial removal, full paths and sublocation totals in reports, showing a hidden custom field again, real alert counts with paging |
| `system/tracked_stock_test.rb` (1) | Serial numbers scanned into a receipt (duplicates refused, count fills the quantity) |
| `system/approvals_test.rb` | Select all / untick / mixed state, selection bar, confirm, bulk approval with a shared note |
| `system/mobile_test.rb` | 390 px layout: tab bar, no horizontal overflow (incl. approvals list/request and item page with a waiting request), More menu; the item page fits 320 px with text widened by letter spacing (font-independent, so it fails on a Mac as it would on CI's wider Linux fonts) |
| `integration/usability_test_fixes_test.rb` (18) | The simulated usability test's fixes (ADR-032): the live "Done counting" warning and tabs, no "reviewer" for approvers, the review's top panel, Use all counts and ticked lines, Keep 40, grammar, no self-notifications; cases on the add form, the last place used, a blank quantity, new vendor by name, plain minimums, Duplicate opening a form, the empty Low stock list; the move message and open-count notice; place types from names, several at once, back to the parent; role summaries and expiry on invites; ordering prompts; empty report columns; opt-in example places and the new business types; no made-up company in the footer |
| `integration/crew_screens_test.rb` (20) | Crew screens (ADR-033): the built-in Crew role and its order, owners never on crew screens; Today (counts to do, the everyday jobs, use first with Throw out, today's waste, no numbers); the short menu; native tabs and More page through `/go/`; Waste in the full menu for food businesses; waste found, logged, listed and usual; a reason required and idempotent retries; lots first to expire and none here; approvals; permissions and places; scans in waste and deliver modes; deliveries kept to the person's store and Add what came in coming back; the crew switch on built-in and custom roles; Crew as the default invite for cafés; café setup; blind counts by default; the waste report by reason at cost |
| `integration/industry_presets_test.rb` (12) | Business types (ADR-034): places, categories, modules and the frontline role's name per type; every type offered at setup; each type's buttons and words on the crew Home; the business type's buttons on any role with crew screens, less the jobs someone can't do (ADR-067); shops writing off damage and loss, not waste; using parts with a job reference (kept for the day, 60 characters) and bringing some back; no job reference for a service; kits set up and used all or nothing; kit rules; restocking a van from where there's spare; Use stock, its kits and Restock in the full app's menu where the business type does those jobs |
| `integration/sizes_and_colours_test.rb` (7) | Variants made in one go with their own SKUs and shared details; starting stock typed into the grid and shown by size and colour; a new size copying details; the item page's sizes and renaming; limits; a Shopify product export (handles, blank titles, image rows) and Size/Colour columns |
| `integration/sales_and_parts_test.rb` (6) | Sales imports (the Sales or usage kind of import, ADR-068) with their columns guessed, matched by SKU, barcode and name with variation, added up, returns, unmatched rows, preview first, taken off stock in the background with a notification, lines that can't apply retried alone; Shopify sales reports and unusable files; Import data, Change stock and the places someone can change stock at; parts found by other part numbers and the vendor's; part numbers imported; the same file uploaded again only takes off what the first upload didn't |
| `integration/sales_import_parity_test.rb` (11) | Sales imports as a kind of import give the movements the separate sales import gave (recorded side by side before it was removed): match rules, lines added up, returns, lots, units, packs, serial numbers, approvals and thresholds, negative stock, places, trying again and the same file twice |
| `integration/demo_account_test.rb` (12) | The demo account (ADR-046): the sign-in page's box and one-tap button, only with `DEMO_ACCOUNT`; the short password; the example business; the nightly rebuild throwing away the day's changes at the same address, keeping everyone signed in and putting back a changed password; organizations with real people left alone and a regular account never taken over; the job; no lockout; every turned-off action refused (password, profile, deletion, two-step, devices, invitations, tokens, deletion, billing, support, photos, imports, new organizations); roles viewable but not added, changed or deleted; settings working but the name kept; no email to it; no IP addresses kept; each address's changes capped |
| `integration/demo_site_test.rb` (8) | The demo site (ADR-035): the business picker and banner, one-tap sign-in and its limits, the home page opening the picker, every turned-off action refused with a message (invitations, password, profile, members, API tokens, billing, deletion), sign-up and password resets off, settings still working, the nightly rebuild with Kestrel Steel and no support login, and nothing happening without `DEMO_SITE` |
| `integration/public_site_test.rb` (17) | The public site (ADR-036, ADR-038): the home page and its industry links, the product tour as tabs whose panels all read without the script, questions and answers with matching structured data (the price only during the beta), every feature by area, the comparison (every row for all three, where they're ahead, sources and dates, only four kinds of answer), the Bunker41 Inc. footer, each business page's real screenshots, what its business type starts with (places, categories, staff buttons from the presets) and sign-up as that business type, every screenshot present with a dark capture, the panel beside sign-in and sign-up (not on the demo site), the business type carried into setup, unknown pages and types, demo links only with `DEMO_SITE_URL`, signed-in visitors, the sitemap and robots.txt, and the demo site not indexed |
| `integration/beta_test.rb` (7) | The free beta (ADR-037): off by default; the label on the public site, sign-in pages and in the app; the strip across the top of every page, hideable, not on `/beta` or the demo site; `/beta` quoting the notice days and linking the Terms' beta clause; "Free during the beta" at sign-up; billing off even with Stripe keys; organizations stamped and listed with their owners |
| `integration/feedback_test.rb` (6) | "Send feedback": menu links from the current page; the email to support with message, organization, page and device, reply-to the sender; empty and overlong messages refused; only on-site return paths; outside an organization; 5 an hour; signed out and demo site |
| `integration/legal_pages_test.rb` (4) | The Terms (company, beta clause, contents links match sections, Ontario) and Privacy Policy (PIPEDA, the Privacy Commissioner, Privacy Officer, providers, data location), facts from `LEGAL_*` and `BETA_NOTICE_DAYS`, sign-up links and the footers |
| `integration/error_reports_test.rb` (3) | `solid_errors` tables in place; errors recorded with ids and no params; `/support/errors` for staff with two-factor sign-in only; resolved reports over 90 days old cleared |
| `integration/import_columns_and_places_test.rb` (5) | Headers matched by their words, the description as name, Sortly unchanged; "Shelf A1" finding Warehouse › Shelf A1 with the full path and cost / minimum / vendor in the preview; two places with one name a problem, not a guess; a stale preview checked again, and the done screen's own reason; place types from names |
| `models/count_date_on_move_test.rb` (2) | Stock moved into an empty place keeps its count date; uncounted stock passes nothing on |
| `system/usability_test_fixes_test.rb` (4) | A number typed just before Done counting is sent first and the warning knows; tabs follow the count; a place's type follows its name; "/" from a ticked checkbox |
| `system/help_guides_test.rb` (4) | The guides in a browser: "On this page" marks the section being read, a screenshot opens larger and closes back to its link, search answers as you type without losing the box, and on a phone both lists fold into disclosures that open |
| `system/public_site_tour_test.rb` (2) | The home page's product tour: one panel at a time, by click and by arrow keys with focus following (wrapping from the first tab to the last); questions open to their answers |
| `system/crew_screens_test.rb` (2) | A crew member logs waste on a phone and finds the jobs in More; in the native apps, choosing the item happens in place and saving swaps the screen instead of stacking one |
| `system/searchable_select_test.rb` (4) | Long dropdowns: search and choose, the required message and focus, keyboard (typing opens a search, arrows, Escape), a value set from code, the full-screen list on a phone, the time zone saved from a search. `pick` in `ApplicationSystemTestCase` chooses from either kind of dropdown |

## 5. Acceptance scenarios

| Scenario | Evidence |
|---|---|
| A — first run to first item | `system/first_run_test.rb` |
| B — move 5 of 25 between locations | `stock_flow_test.rb` |
| C — unknown barcode → create item | `stock_flow_test.rb` (scan endpoint offers creation, never auto-creates), `counting_test.rb` (unknown scans logged, no stock) |
| D — two counters, discrepancy, recount, reconcile | `counting_test.rb` |
| E — movement during a count preserved | `counting_test.rb` |
| F — offline counting, replay once | `api_test.rb` (mutations), `stock_counts_flow_test.rb` (offline-cacheable pages), `system/offline_counting_test.rb`; the iOS app in the simulator with its server stopped (ADR-047) |
| G — serialized tool checkout/return/history | `workflows_test.rb` |
| H — PO approval + partial receipts | `workflows_test.rb`, `workflow_pages_test.rb` |
| I — tenant isolation | `tenant_isolation_test.rb`, `api_test.rb`, `tenant_streams_channel_test.rb` |
| J — native shells | iOS/Android unit tests + simulator/emulator builds pass; both apps are in the stores and run on phones; a generic Bluetooth hand scanner tried in both (docs/HAND_SCANNERS.md); camera scanning and background replay **not written down as verified on devices**; push not built |

## 6. Performance benchmark

`script/benchmark.rb` on the development database (PostgreSQL 18.2, Apple-silicon laptop), organization with
100,000 items and 133,334 stock levels:

| Operation | Time |
|---|---|
| Items list page 1 / page 200 (offset 10k) | 1.8 ms / 0.9 ms |
| Search: full text + trigram / exact SKU / barcode resolver | 0.9 / 1.0 / 1.1 ms |
| Category + low-stock filter | 1.8 ms |
| Dashboard stats | 1.1 ms |
| Valuation report (all items) | 29 ms |
| Ledger post (sequential average) | 9.0 ms |
| Ledger throughput, 8 threads in one process | 136 posts/s (Ruby-bound; scale with processes) |
| Start a 27,143-line count | 625 ms |
| Record a count entry | 13.7 ms |
| Count review analysis (27k lines) | 1.27 s — optimization candidate |
| Ledger verifier (whole org) | 419 ms |

Query times are database time for the query objects, not full page renders.

## 7. Not covered by automated tests

* Live camera decoding on phones (web) and on devices (native).
* Native background replay and Universal/App Links on real devices. Push notifications aren't built.
* Phomemo label printing with a real printer (ADR-063).
* Hand scanners other than one generic Bluetooth scanner (docs/HAND_SCANNERS.md §5).
* Stripe Checkout/portal against a Stripe sandbox (webhook handling is tested with signed payloads).
* Purchase order charge totals (tax/shipping/discount arithmetic).
* Screen-reader and other assistive-technology testing by people (ACCESSIBILITY.md §5).
* Load testing beyond the single-machine benchmark.
