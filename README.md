# Magpie Inventory

Magpie is an open source inventory management system for small and mid-sized teams with stock in more than one
place. Use it at [magpieinventory.com](https://magpieinventory.com), where we run it for you (the sign-in page has a
demo account to try with one tap), or run your own copy with Docker (below). It's licensed under the AGPL-3.0.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="app/assets/images/marketing/dashboard-dark.webp">
  <img src="app/assets/images/marketing/dashboard.webp" width="800" alt="Magpie's Home screen: buttons to continue counting, move, receive and use stock; what needs attention, such as approvals and late deliveries; and a stock health ring showing how many items are healthy, low or out of stock.">
</picture>

Counting comes first. Several people scan at once (also offline), a first count can start before any items exist,
stock changes only after review, and each count records how accurate the records were. Around that: items,
locations, stock movements, labels, approvals, check-outs, purchase orders, alerts, reports, imports and an API. It
runs in the browser, installs as a web app, and comes as an app for iPhone and iPad
([App Store](https://apps.apple.com/app/id6742420624)) and Android
([Google Play](https://play.google.com/store/apps/details?id=ca.bunker41.magpie)), built with Hotwire Native.
Why counting first: docs/DECISIONS.md ADR-023.

Brand: logo, colours and icons are in `app/assets/images/brand` (design/brand/README.md); names and addresses in
`config/brand.yml` or the `BRAND_*` environment variables.

## Run your own copy

On a computer or server with Docker:

```sh
curl -fsSLO https://raw.githubusercontent.com/Bunker41-Inc/magpie-inventory/main/self-hosting/install.sh
bash install.sh
```

It asks how people will reach it, who runs it and your mail settings, then starts Magpie with its database and nightly
backups. [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md) has the details; [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)
covers building from source and deploying with Kamal.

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
DEMO_ACCOUNT=1 bin/rails demo:account # the shared demo account, demo@example.com / demo123 (ADR-046; not with the seeds' demo login)
ruby script/marketing_screenshots.rb # refresh the public site's screenshots from the running app (ADR-036)
bin/rails runner script/share_cards.rb # then the link-preview pictures made from them (ADR-084)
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
| [ACCESSIBILITY.md](ACCESSIBILITY.md) | Accessibility statement: what it works with, known limitations, reporting a barrier |
| [docs/ACCESSIBILITY.md](docs/ACCESSIBILITY.md) | WCAG 2.2 AA audit, automated checks, known gaps |
| [docs/TESTING.md](docs/TESTING.md) | Test strategy, latest results, benchmark |
| [docs/SELF_HOSTING.md](docs/SELF_HOSTING.md) | Running your own copy with Docker: the install script, settings, backups, updates |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | Running your own copy: environment variables, Kamal, database, backups, storage, Stripe |
| [docs/RELEASING.md](docs/RELEASING.md) | Branches (gitflow), releases, hotfixes, the published image |
| [CHANGELOG.md](CHANGELOG.md) | What changed in each release |
| [docs/NATIVE.md](docs/NATIVE.md) | iOS/Android bridge contract (+ `native/*/README.md`) |
| `/docs/api` (in the app) | API reference |
| `/help` (in the app) | End-user help center |

## Status

The web app is live at [magpieinventory.com](https://magpieinventory.com), in beta, since 2026-12-01. The iPhone and
iPad app is on the [App Store](https://apps.apple.com/app/id6742420624) and the Android app on
[Google Play](https://play.google.com/store/apps/details?id=ca.bunker41.magpie).

## Sponsoring Magpie

Magpie is developed and maintained by Bunker41 Inc., in Sault Ste. Marie, Ontario. Hardware makers, platforms and
technology companies that want open inventory software to grow can become founding sponsors: the levels, what
sponsorship supports, what's planned and how to start are at
[magpieinventory.com/sponsors](https://magpieinventory.com/sponsors). Sponsorship provides no equity, exclusivity or
control over the project, and it isn't a charitable donation.

## License

Copyright © 2026 Bunker41 Inc.

Magpie is open source under the [GNU Affero General Public License, version 3](LICENSE) (AGPL-3.0). You may use,
copy, change and share it. If you change it and let other people use your copy over a network, the license asks you
to offer them its source code under the same license: point `SOURCE_CODE_URL` at your repository, and the
"Source code" links in the footers and Help will follow. The Magpie name, logo and app icon aren't covered by the
license ([TRADEMARKS.md](TRADEMARKS.md)).

Report security problems privately ([SECURITY.md](SECURITY.md)). Pull requests aren't accepted at the moment; when they
are, contributors will be asked to sign a contributor agreement first. Bugs, ideas and accessibility barriers are
welcome as issues ([CONTRIBUTING.md](CONTRIBUTING.md)), and everyone follows the [code of conduct](CODE_OF_CONDUCT.md).
