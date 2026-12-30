# Deployment

> Status: living document. How to run Magpie on a server of your own with Kamal: one host running the app, its
> database and a nightly backup. For the quicker way, a prebuilt image and an install script with Docker Compose, see
> [SELF_HOSTING.md](SELF_HOSTING.md); the settings below apply to both. If you run a copy for other people, read [TRADEMARKS.md](../TRADEMARKS.md) and
> [LICENSE](../LICENSE) (AGPL-3.0) first.

## 1. What runs in production

| Piece | Notes |
|---|---|
| App image | One Docker image (`Dockerfile`): Puma behind Thruster, pushed to the registry you name (e.g. GitHub's, `ghcr.io`). |
| `magpie-web-<version>` | Serves HTTP and runs the jobs: Solid Queue inside Puma (`SOLID_QUEUE_IN_PUMA`) for alerts, imports, exports, webhooks, recurring counts and purges. One Puma process, capped at 1200 MB. kamal-proxy terminates TLS and health-checks `/up`; it can be shared with other apps on the server. |
| `magpie-db` | PostgreSQL 18 (15+ is required for `NULLS NOT DISTINCT` indexes). Four databases: primary, cache, queue, cable. Only Magpie's containers can reach it (the `magpie` Docker network); no published port. |
| `magpie-backup` | A nightly `pg_dump` and file snapshot, 14 days kept on the server (§4). |
| Files | Active Storage on the server's disk, served only through the app's authorization check (§5). |
| SMTP | Any mail relay: confirmation, password reset, invitations, alerts, digests. |
| Optional | Stripe (billing, §6), APNs/FCM (push, not implemented yet). |

No Redis, no Kubernetes, no separate search service. A separate `job` role, managed PostgreSQL and S3 storage still
work (§2) for a deployment that outgrows one host.

## 2. Secrets and environment variables

Secrets go in the production credentials, the standard Rails way. Everything else is an environment variable, set
under `env: clear:` in your destination file (§3).

**Secrets**

Run `bin/rails credentials:edit --environment production`. It makes `config/credentials/production.yml.enc`, which
is encrypted and meant to be committed, and `config/credentials/production.key`, which opens it. Never commit the key
(`.gitignore` keeps it out), keep a copy somewhere other than this machine, and give it to the app as
`RAILS_MASTER_KEY`. Only production reads these credentials, so development and test never see them.

```yaml
secret_key_base: …               # already in a new file
active_record_encryption:        # bin/rails db:encryption:init prints these three
  primary_key: …
  deterministic_key: …
  key_derivation_salt: …
database:
  password: …                    # a long random one, e.g. from `openssl rand -hex 24`
smtp:                            # leave out for a relay that allows your server's IP
  user_name: …
  password: …
# stripe:                        # billing (§6)
#   secret_key: rk_live_…
#   webhook_secret: whsec_…
# aws:                           # ACTIVE_STORAGE_SERVICE=amazon without an IAM role
#   access_key_id: …
#   secret_access_key: …
```

Each can come from the environment variable beside it instead, which wins over the credentials:

| In the credentials | Or the variable | Purpose |
|---|---|---|
| `secret_key_base` | `SECRET_KEY_BASE` | Signs and encrypts sessions and cookies. |
| `active_record_encryption.*` | `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `…_DETERMINISTIC_KEY`, `…_KEY_DERIVATION_SALT` | Encrypt two-step sign-in secrets and webhook secrets. **The app refuses to boot without them**, and losing them makes those secrets unreadable, so never regenerate them once there's data. |
| `database.password` | `DATABASE_PASSWORD` | With `config/deploy.yml` the database container needs it too: `.kamal/secrets.production` reads it with `bin/rails credentials:fetch`. |
| `smtp.user_name`, `smtp.password` | `SMTP_USERNAME`, `SMTP_PASSWORD` | The mail relay's login (PLAIN auth). |
| `stripe.secret_key`, `stripe.webhook_secret` | `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET` | Billing (§6), hidden until a key is set. |
| `aws.access_key_id`, `aws.secret_access_key` | `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | S3 storage, unless the host has an IAM role. |

**Required settings**

| Variable | Purpose |
|---|---|
| `DATABASE_HOST`, `DATABASE_USERNAME` | One server for all four databases, which `config/database.yml` names. With `config/deploy.yml`: `magpie-db` and `magpie`. For separate servers, `DATABASE_URL`, `CACHE_DATABASE_URL`, `QUEUE_DATABASE_URL` and `CABLE_DATABASE_URL` instead. |
| `APP_HOST` | Public host name, e.g. `inventory.example.com`. The default, `magpieinventory.com`, is the hosted service's. Used for mail links, host authorization and the proxy. |
| `ACTIVE_STORAGE_SERVICE` | `local` (files on the server, §5; set in `config/deploy.yml`) or `amazon` (the app's default), which needs `S3_BUCKET`, `S3_REGION` (+ the access keys above unless the host has an IAM role); `S3_ENDPOINT` and `S3_FORCE_PATH_STYLE=true` for non-AWS providers (R2, MinIO, Spaces…). |
| `SMTP_ADDRESS`, `SMTP_PORT` (default 587) | Mail relay. Its login is a secret (above). |
| `BRAND_MAILER_FROM` | Sender, e.g. `Your Inventory <no-reply@example.com>`. Must be a domain you can send from (SPF/DKIM, §3a). |

**Optional settings**

| Variable | Default | Purpose |
|---|---|---|
| `APP_HOSTS` | `APP_HOST` | Extra allowed hosts, comma-separated. |
| `LABEL_BASE_URL` | request URL | Host printed into label QR codes. Printed labels outlive any host change, so pick the host you'll keep. Staging should point at staging (`config/deploy.staging.yml`), so its labels never resolve to production records. |
| `BRAND_NAME`, `BRAND_SHORT_NAME`, `BRAND_SUPPORT_EMAIL`, `BRAND_LEGAL_ENTITY` | Magpie; `support@magpieinventory.com`; `BRAND_MAKER`, then the brand name | Brand (see `config/brand.yml`). `BRAND_LEGAL_ENTITY` is the company named in the Terms, Privacy Policy and emails. The support address receives "Send feedback" and privacy requests. The defaults are the hosted service's: set your own (TRADEMARKS.md). |
| `BRAND_MAKER`, `BRAND_MAKER_URL` | `Bunker41 Inc.`, `https://bunker41.ca` | "A product of …" in the signed-out footers; an empty `BRAND_MAKER` leaves it out. |
| `SOURCE_CODE_URL` | this repository on GitHub | The "Source code" link in the footers and Help. If you change the code and others use your copy, point it at your changed source: the AGPL (`LICENSE`, section 13) asks you to offer it to them. |
| `LEGAL_PAGES` | unset | Without the public site, the Terms of Service and Privacy Policy aren't shown, linked or agreed to at sign-up: they're the hosted service's. `LEGAL_PAGES=1` shows them, once you've had your own reviewed (`app/views/legal`, `LEGAL_*` below). |
| `FORCE_SSL` | `true` | `false` serves plain HTTP, for trying a copy on your own computer or network (`docs/SELF_HOSTING.md`). Set `ASSUME_SSL=false` with it. |
| `PUBLIC_SITE`, `OPEN_SIGNUP` | unset (off in production) | `PUBLIC_SITE=1` publishes magpieinventory.com's own site (ADR-036): the home page, `/features`, `/compare`, the pages for each kind of business and the sitemap, with anyone free to sign up. Leave it unset for your copy: the address opens on sign-in, search engines are asked to stay away, and once the first account exists (yours) people join by invitation. `OPEN_SIGNUP=1` lets anyone create an account without the public site. Development and test have the public site on unless `PUBLIC_SITE=0`. |
| `BETA`, `BETA_NOTICE_DAYS` | unset; 30 | `BETA=1` runs a free beta (ADR-037): the "Beta" label, "Free during the beta", `/beta`, organizations stamped with `beta_joined_at`, and billing kept off even with Stripe keys. `BETA_NOTICE_DAYS` is the notice owners get before fees, quoted by `/beta` and the Terms. `bin/rails beta:organizations` lists who joined. |
| `LEGAL_JURISDICTION`, `LEGAL_DATA_LOCATION`, `LEGAL_BACKUP_RETENTION_DAYS`, `LEGAL_PROVIDER_HOSTING`, `LEGAL_PROVIDER_STORAGE`, `LEGAL_PROVIDER_EMAIL` | Ontario; unset; 30; unset | Facts the Terms and Privacy Policy state (`config/legal.yml`). **Check each before inviting anyone:** the province whose law governs, where data is stored (e.g. `Canada`), how long backups are kept (match §4), and the providers' names (e.g. `Amazon Web Services`). Unset providers are described without a name. Set them in your destination file. The Terms and Privacy Policy themselves (`app/views/legal`) are the hosted service's; have your own reviewed. |
| `SOLIDERRORS_SEND_EMAILS`, `SOLIDERRORS_EMAIL_TO` | unset → no email | Email each new error to that address. Errors are always recorded in the database and shown to staff at `/support/errors`. |
| `CHECK_IN_EMAILS`, `CHECK_IN_SIGNATURE`, `BRAND_MAILING_ADDRESS` | unset; "The Magpie team"; unset | `CHECK_IN_EMAILS=1` is for magpieinventory.com: getting-started emails in a new organization's first month, invitation reminders, and a morning summary of new organizations to the support address (ADR-098). `CHECK_IN_SIGNATURE` signs them (a person's name reads better). `BRAND_MAILING_ADDRESS`, shown at their foot with the company's name, is the mailing address anti-spam law expects in them. |
| `DEMO_ACCOUNT` | unset | `DEMO_ACCOUNT=1` is for magpieinventory.com: a shared demo account, `demo@example.com` / `demo123`, shown on the sign-in page and given to app reviewers (ADR-046). Restricted so it can't be abused, and rebuilt every night at 3am Eastern. Run `bin/rails demo:account` once after setting it, to create it before the first night. Leave it unset for your copy: the password is public. |
| `DEMO_SITE_URL` | unset → no demo links | A public demo site (§3b), e.g. `https://demo.example.com`: the public site's "Try the demo" buttons open its business picker. |
| `STRIPE_PRICE_DEFAULT`, `TRIAL_DAYS` | unset | Billing (§6); its keys are secrets (above). |
| `APPLE_APP_IDS` | unset | `TEAMID.<bundle id>` (comma-separated for more apps) for `/.well-known/apple-app-site-association`. |
| `ANDROID_APP_PACKAGE`, `ANDROID_CERT_SHA256` | unset | The app's package name and its Play app-signing SHA-256 fingerprint, for `/.well-known/assetlinks.json`. |
| `WEB_CONCURRENCY`, `RAILS_MAX_THREADS`, `JOB_CONCURRENCY` | unset / 3 / 1 | Puma reads `WEB_CONCURRENCY`: any value starts a cluster, a master plus that many workers. `config/deploy.yml` leaves it unset (one process) to save memory. Solid Queue processes: the ledger is Ruby-bound (≈136 posts/s per process in the benchmark), so add processes before threads. |
| `RAILS_LOG_LEVEL` | `info` | |
| `ASSUME_SSL` | `true` | Keep `true` behind kamal-proxy or a TLS-terminating load balancer. |
| `SOLID_QUEUE_IN_PUMA` | unset | Runs the jobs inside Puma instead of a `job` role. On in `config/deploy.yml` (one host). |

## 3. Deploying with Kamal

`config/deploy.yml` holds what every deployment shares: the app, its network and memory cap, the database and backup
accessories, and where data lives on the server. What's yours:

| File | Holds |
|---|---|
| `config/credentials/production.yml.enc` | Your secrets, encrypted (§2). Commit it: Kamal builds the image from your last commit. |
| `config/credentials/production.key` | The key to them. Never committed (`.gitignore`); keep a copy somewhere other than this machine. |
| `config/deploy.production.yml` (from `config/deploy.production.yml.example`; not committed) | The server's address, the domain, the registry and image name, SSH settings, mail relay, brand and legal facts. Kamal merges it over `config/deploy.yml` when you pass `-d production`. |
| `.kamal/secrets.production` (from `.kamal/secrets.production.example`; not committed) | The commands Kamal runs for what it passes to the server: `RAILS_MASTER_KEY` from the key file, the database password for the database container (`bin/rails credentials:fetch`), and your registry token from the shell (`KAMAL_REGISTRY_PASSWORD`). |

`bin/kamal` without `-d` refuses to run: `config/deploy.yml` has no server of its own.

### What you need

* A Linux server (x86-64) you can reach over SSH as root. Magpie's container is capped at 1200 MB and PostgreSQL
  uses a little more, so start with at least 2 GB of memory and check `docker stats` (below).
* A domain whose DNS you control, a mail relay that can send from it, and a container registry.
* Ruby and this repository on the machine you deploy from; `bin/kamal` comes with the bundle.

### One-time setup

1. **Your files:** copy the two examples above and fill them in.
2. **Secrets:** `bin/rails credentials:edit --environment production`, filled in as §2 shows: paste what
   `bin/rails db:encryption:init` prints, and add a database password and your mail relay's login. Commit
   `config/credentials/production.yml.enc`, and keep a copy of `config/credentials/production.key` somewhere safe.
3. **DNS:** an A record for your host → the server's address (§3a). kamal-proxy asks Let's Encrypt for the
   certificate on the first request, so DNS has to resolve first.
4. **Mail:** your domain verified with the relay (SPF, DKIM), and `BRAND_MAILER_FROM` on that domain.
5. **The server.** Kamal installs Docker; then, as root, make Magpie's network and data folders:
   ```sh
   bin/kamal server bootstrap -d production            # installs Docker if it isn't there
   ssh root@<server>
   docker network create magpie
   mkdir -p /mnt/magpie_data/db /mnt/magpie_data/backups /mnt/magpie_data/storage
   chown 1000:1000 /mnt/magpie_data/storage            # the image's rails user
   ```
   Better still, put `/mnt/magpie_data` on its own disk (a cloud volume, which providers usually encrypt at rest) and
   make Docker wait for it at boot, so PostgreSQL never starts on an empty folder:
   ```sh
   mkdir -p /etc/systemd/system/docker.service.d
   printf '[Unit]\nRequiresMountsFor=/mnt/magpie_data\n' > /etc/systemd/system/docker.service.d/magpie-data.conf
   systemctl daemon-reload
   ```
   On a small server, a swap file keeps a deploy (old and new containers side by side for a moment) from running it
   out of memory:
   ```sh
   fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
   echo '/swapfile none swap sw 0 0' >> /etc/fstab
   ```
6. **First deploy:**
   ```sh
   bin/kamal setup -d production     # boots magpie-db and magpie-backup, kamal-proxy if needed, then the app
   ```
   On boot the web container runs `bin/rails db:prepare`: the first time it creates the four databases and loads the
   schema, and afterwards it migrates. Development seeds are skipped in production.
7. **Once it's up:** make yourself support staff
   (`bin/kamal app exec -d production "bin/rails 'support:staff[you@example.com]'"`), add an uptime check on
   `https://<your host>/up`, run `bin/kamal accessory exec backup -d production --reuse "bash /backup.sh now"` once to
   see a backup land, start copying backups off the server (§4), and check memory (below).

### Releases

```sh
git switch main
bin/kamal deploy -d production                  # builds the last commit on main
git tag -a v2026.12.01 -m "Deployed 2026-12-01"
bin/kamal logs -d production                    # also: console, dbc, shell, verify-ledger
bin/kamal rollback <version> -d production      # a previous image, still on the server
```

`.kamal/hooks/pre-build` refuses a branch other than `main` or uncommitted changes, and when the repository has an
`origin` remote, a `main` that isn't `origin/main`; `ALLOW_DEPLOY_ANY_BRANCH=1` overrides it. Migrations run when the
new container boots, while the old one is still serving, so a migration must work with the code before it: add
columns and tables first, and remove them in a later release.

**When an update brings a newer Kamal,** it may need a newer kamal-proxy than the server runs, and `bin/kamal deploy`
stops with "kamal-proxy version … is too old". `bin/kamal proxy details -d production` shows the one running;
`bin/kamal proxy reboot -d production` replaces it. That interrupts every app behind the proxy for a moment, so pick a
quiet time. Kamal 2.13 needs kamal-proxy 0.10.5, which fixes two security advisories.

`bin/kamal verify-ledger -d production` runs `bin/rails inventory:verify`, which exits non-zero on any mismatch.

### Memory

Magpie's container is capped at 1200 MB (`options: memory` in `config/deploy.yml`, which your destination file can
override): if it goes over, only Magpie's processes are stopped, not other apps' on the same server. After the first
deploy, and again after a busy day:

```sh
ssh root@<server> 'free -m; docker stats --no-stream'
```

If Magpie sits near its cap, raise it. If available memory stays low or swap is in steady use, move to a bigger
server.

## 3a. Domain, DNS and mail

The app serves the public pages and the product from the same host, so there's no separate marketing site.

| Record | Points at | Why |
|---|---|---|
| Your host, A | The server's address | The app; kamal-proxy requests the TLS certificate once this resolves |
| `www.` | A redirect to your host at the DNS provider, if you want one | Not served by the app (host authorization allows `APP_HOST` and `APP_HOSTS` only) |
| SPF, DKIM and DMARC for the sending domain | Your mail relay's values | So mail from `BRAND_MAILER_FROM` is delivered, not junked |

Set up an inbox for `BRAND_SUPPORT_EMAIL`: the app shows it as the support address. The privacy policy URL for store
listings is `https://<your host>/legal/privacy`.

## 3b. A public demo site

A separate deployment where prospects try example businesses with one tap (ADR-035), as `bin/kamal deploy -d demo`
(`config/deploy.demo.yml` sets `DEMO_SITE=1` and its host).

**Not set up yet.** `config/deploy.demo.yml` refuses to run: as a destination of `config/deploy.yml` on the same server
as production it would use production's `magpie-db` and `magpie-backup` (accessory names follow the service name) and
its data folder. Setting it up means its own service name, hosts, database, volume paths and network in that file,
and `.kamal/secrets.demo`. Its nightly rebuild (Kestrel Steel's 30,000 parts) is heavy, so give it a host of its own.

* **Its own database.** A server or databases used for nothing else, with "demo" in the primary database's name
  (e.g. `magpie_demo`). The nightly reset empties the primary database and refuses one without "demo" in its name.
  **Never set `DEMO_SITE` on a real site.**
* **No Stripe or SMTP settings.** With `DEMO_SITE=1` no email is sent, and billing, invitations, sign-up, password
  resets, password and email changes, two-step setup, account deletion, profile photos and logos, member and ownership
  changes, support access, API tokens and webhooks are turned off. A banner on every page says the logins are shared.
* **The data:** after the first deploy, run `bin/kamal app exec -d demo "bin/rails demo:reset"` once (about 5
  minutes, most of it Kestrel Steel's 30,000 parts; `DEMO_KESTREL_ITEMS` makes it smaller). `DemoResetJob` then wipes
  and rebuilds it every night at 3am Eastern. Every demo login uses the password in `Demo::PASSWORD`; the sign-in page
  shows them as buttons, by business.

## 3c. Staging

**Not set up yet**, for the same reason: `config/deploy.staging.yml` refuses to run until it has its own service
name, hosts, accessories, volume paths and network, and `.kamal/secrets.staging`. Labels printed on staging point at
staging (`LABEL_BASE_URL`), so they never resolve to production records.

## 4. Database

* PostgreSQL 18 in the `magpie-db` container, its data in `/mnt/magpie_data/db` on the server. The `magpie` role owns
  the four databases; it's the image's superuser, which `db:prepare` needs to create them and `pg_trgm`. Nothing
  outside Magpie's containers can connect.
* Migrations run automatically on deploy. Ledger tables are append-only (triggers); never "fix" stock with SQL —
  post a correcting adjustment or reversal in the app.
* **Backups on the server:** every night at 08:30 UTC, `magpie-backup` dumps `magpie_inventory_production` and
  snapshots the uploaded files into `/mnt/magpie_data/backups`, keeping 14 days of each
  (`config/backup/pg-backup.sh`). Unchanged files are hard links to the night before, so 14 nights take about the
  space of one. The cache, queue and cable databases aren't dumped; a restore recreates them empty.
* **Copy them off the server.** A backup on the same disk doesn't survive losing the server. Copy each night somewhere
  else, encrypted; for example, from another machine, with [age](https://age-encryption.org):
  ```sh
  ssh root@<server> 'tar -C /mnt/magpie_data/backups -cf - magpie_inventory_production-YYYY-MM-DD.dump storage-YYYY-MM-DD' \
    | age -r <your age public key> > magpie-YYYY-MM-DD.tar.age
  ```
  Check a dump before you rely on it: `bin/kamal accessory exec backup -d production --reuse "pg_restore --list /backups/<dump>"`.
* **What this doesn't cover:** there's no point-in-time recovery. Losing the server loses the changes since the last
  nightly dump, up to a day. A managed PostgreSQL closes that gap (`DATABASE_URL` and friends, §2).

```sh
bin/kamal accessory exec backup -d production --reuse "bash /backup.sh now"    # a backup now
bin/kamal accessory exec backup -d production --reuse "ls -lh /backups"        # what's there
# Restoring replaces the database, so stop the app first:
bin/kamal app stop -d production
bin/kamal accessory exec backup -d production --reuse "pg_restore --clean --if-exists --single-transaction -d magpie_inventory_production /backups/magpie_inventory_production-YYYY-MM-DD.dump"
# The same night's files. The backup container only reads the files, so copy them back on the server:
ssh root@<server> 'cp -a /mnt/magpie_data/backups/storage-YYYY-MM-DD/. /mnt/magpie_data/storage/'
bin/kamal app start -d production
bin/kamal verify-ledger -d production
```

Restoring from an off-server copy means putting that night's dump and `storage-YYYY-MM-DD` back into
`/mnt/magpie_data/backups` on a server, then the steps above.

**Restore drill** (before launch, then quarterly): restore a night into a scratch database and check it.

```sh
bin/kamal accessory exec backup -d production --reuse "createdb magpie_restore_check"
bin/kamal accessory exec backup -d production --reuse "pg_restore --no-owner -d magpie_restore_check /backups/magpie_inventory_production-YYYY-MM-DD.dump"
bin/kamal shell -d production        # then, in the container:
DATABASE_URL="postgres://magpie:$DATABASE_PASSWORD@magpie-db/magpie_restore_check" bin/rails inventory:verify
bin/kamal accessory exec backup -d production --reuse "dropdb magpie_restore_check"
```

`inventory:verify` rebuilds every balance from the movement ledger and reports mismatches, so a restored copy can be
checked for internal consistency, not just "it loads".

Organization purge (`OrganizationPurgeJob`, daily) permanently deletes organizations 14 days after an owner schedules
deletion. Backups still contain that data until they age out. The Privacy Policy states the retention from
`LEGAL_BACKUP_RETENTION_DAYS`, so set it to the longest any copy is kept.

## 5. Files

* With `ACTIVE_STORAGE_SERVICE=local`, Active Storage files live in `/mnt/magpie_data/storage` on the server (the
  container's `/rails/storage`). They're only served through `AttachmentsController`, which checks that the
  signed-in person may see them; there's no public URL.
* They're backed up nightly with the database (§4). Image variants (WebP thumbnails) are made with libvips, which is
  in the image, and stored with them: an item photo's two sizes in a background job as it's added, logos and profile
  photos' on first view (ADR-087).
* More than one web host needs shared storage: an S3-compatible **private** bucket (`ACTIVE_STORAGE_SERVICE=amazon`
  and the `S3_*` variables, §2) with public access blocked, an IAM policy limited to `s3:GetObject`, `s3:PutObject`,
  `s3:DeleteObject` and `s3:ListBucket` on that bucket, and versioning or provider backups, since Active Storage
  keeps no old copies.

## 6. Stripe billing (optional)

Billing stays hidden until a Stripe secret key is set (`stripe.secret_key` in the credentials, or `STRIPE_SECRET_KEY`). Prices are **not** invented in code: plans live in
`config/plans.yml` and reference Stripe Price ids from the environment.

1. In Stripe (start in a sandbox), create a Product and recurring Price; set `STRIPE_PRICE_DEFAULT`.
2. Create a **restricted API key** (`rk_…`) with write access to Checkout Sessions, Customers, Customer Portal
   sessions and Subscriptions (read). Put it in the credentials as `stripe.secret_key`.
3. Add a webhook endpoint `https://APP_HOST/webhooks/stripe` subscribed to `checkout.session.completed`,
   `customer.subscription.created|updated|deleted`, `invoice.paid`, `invoice.payment_failed`,
   `charge.dispute.created`, `charge.refunded`, `radar.early_fraud_warning.created`. Put its signing secret in the
   credentials as `stripe.webhook_secret`. Events are verified, replay-limited and processed once.
4. Configure the Customer Portal in the Stripe Dashboard (allowed plan changes, cancellation).
5. **Tax:** Stripe Tax is not enabled in the integration. If you need to collect sales tax/VAT, add tax
   registrations in Stripe first, then enable `automatic_tax` on Checkout — enabling it without a registration
   collects nothing.

## 7. Native apps and deep links

* Set `APPLE_APP_IDS` and `ANDROID_APP_PACKAGE` + `ANDROID_CERT_SHA256` so `/.well-known/*` files are served.
* Release builds point at `https://magpieinventory.com`, the hosted service (`MAGPIE_BASE_URL` in
  `native/ios/project.yml`; `magpie.releaseBaseUrl` and `magpie.appLinkHost` in `native/android/app/build.gradle.kts`),
  and the iOS entitlement is `applinks:magpieinventory.com`. Builds for your own server change those, the bundle ids
  and the app names. Signing keys and team ids are never committed.
* Push notifications are **not implemented** (the delivery job is a placeholder).

## 8. Operations checklist

- [ ] Production credentials made and committed; `config/credentials/production.key` never committed, with a copy kept
      off this machine; the encryption keys never regenerated.
- [ ] Nightly backups landing on the server and copied off it (§4); restore drill done; `inventory:verify` run regularly.
- [ ] Memory checked after the first deploy (§3).
- [ ] SPF, DKIM and DMARC for the sending domain.
- [ ] Error reports: `solid_errors` records errors in the primary database (ADR-037). Staff with two-factor sign-in
      read them at `/support/errors` (also linked from `/support`). Set `SOLIDERRORS_SEND_EMAILS=true` and
      `SOLIDERRORS_EMAIL_TO` to be emailed about new ones.
- [ ] Uptime check on `https://<your host>/up`; alert on job failures (`SolidQueue::FailedExecution`).
- [ ] Terms and Privacy Policy (`app/views/legal`) reviewed by a lawyer, and the `LEGAL_*` facts set for this deployment.
- [ ] Support staff: `bin/rails 'support:staff[person@example.com]'` (and `support:unstaff`) on the server; each needs
      two-factor sign-in before opening a customer's organization (ADR-029). There's no screen that makes someone staff.
- [ ] Brand variables set (`config/brand.yml`, TRADEMARKS.md). Logo and icons are in `app/assets/images/brand`;
      `bin/rails brand:assets` re-renders `public/` icons and launch images.
