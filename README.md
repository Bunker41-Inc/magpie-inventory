# Magpie Inventory

Inventory counting for small and mid-sized teams. Several people scan at once (also offline), a first count can
start before any items exist, stock changes only after review, and each count records how accurate the records
were. Around that: items, locations, stock movements, labels, approvals, check-outs, jobs, purchase orders, pick
lists, alerts, reports, imports and an API. Web, installable PWA, and Hotwire Native shells for iOS and Android.
Why counting first: docs/DECISIONS.md ADR-023.

Brand: logo, colours and icons are in `app/assets/images/brand` (design/brand/README.md); names and addresses in
`config/brand.yml` or the `BRAND_*` environment variables.

## Stack

Ruby 3.4.13 · Rails 8.1 · PostgreSQL 15+ (developed on 18) · Hotwire (Turbo + Stimulus) · Tailwind CSS 4 ·
importmap · Devise · Solid Queue / Cache / Cable · Kamal · Minitest + Capybara.
Native: Swift + Hotwire Native iOS, Kotlin + Hotwire Native Android. No Redis, no SPA framework.

## Getting started

Requirements: Ruby 3.4.13, PostgreSQL 15+, libvips, Chrome (system tests).

```sh
bin/setup --skip-server        # gems, databases
bin/rails db:seed              # demo organization: demo@example.com / "demo password 123"
                               # plus example businesses on the same password, each with an owner and a frontline login:
                               # cafe.owner / cafe.crew, plumbing.owner / plumbing.tech, salon.owner / salon.stylist,
                               # clothing.owner / clothing.staff (all @example.com)
DEMO_SITE=1 bin/rails demo:reset    # the public demo site's data (wipes the database; docs/DEPLOYMENT.md §3b)
ruby script/marketing_screenshots.rb # refresh the public site's screenshots from the running app (ADR-036)
bin/rails demo:large           # optional: adds a 30,000-part account with two months of history to the same login (about 3 minutes)
bin/dev                        # http://localhost:3000 (web, Tailwind watcher, Solid Queue)
```

## Everyday commands

```sh
bin/rails test                 # unit + integration
bin/rails test:system          # browser tests (headless Chrome)
bin/rubocop && bin/brakeman --no-pager
bin/rails inventory:verify     # rebuild every balance from the ledger and compare
```

## How it fits together

* **Tenancy:** every organization lives under `/o/<slug>`; membership is re-checked on each request; composite
  foreign keys stop cross-tenant references in the database.
* **Stock ledger:** `Inventory::Ledger.post!` is the only code that changes stock. Movements are append-only
  (database triggers), idempotent by key, locked in a fixed order, and balances can always be rebuilt from them.
* **Same logic everywhere:** HTML controllers, the JSON API, offline sync and the native apps all call the same domain
  operations. Native code only adds device capabilities (camera, haptics, durable queue).

## Documentation

| Doc | Contents |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | System shape, domains, tenancy, ledger, offline |
| [docs/DATA_MODEL.md](docs/DATA_MODEL.md) | Tables and invariants |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Architecture decision records and product assumptions |
| [docs/SECURITY.md](docs/SECURITY.md) | Threat model and controls |
| [docs/ACCESSIBILITY.md](docs/ACCESSIBILITY.md) | WCAG 2.2 AA audit, automated checks, known gaps |
| [docs/TESTING.md](docs/TESTING.md) | Test strategy, latest results, benchmark |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | Running your own copy: environment variables, Kamal, database, backups, storage, Stripe |
| [docs/NATIVE.md](docs/NATIVE.md) | iOS/Android bridge contract (+ `native/*/README.md`) |
| `/docs/api` (in the app) | API reference |
| `/help` (in the app) | End-user help center |

## Status

Not yet deployed. Native apps build and pass unit tests on simulator/emulator but have not been tested on physical
devices or submitted to app stores.

## License

Magpie is source-available under the [O'Saasy License](LICENSE.md): you may use, copy, change and share the code,
and run it for yourself or your own organization, but not offer it to others as a hosted service that competes with
Magpie's own. LICENSE.md has the exact terms. The Magpie name, logo and app icon aren't covered by it
([TRADEMARKS.md](TRADEMARKS.md)).

Report security problems privately ([SECURITY.md](SECURITY.md)). Pull requests aren't accepted at the moment.
