# Running your own copy

> Status: living document. The quickest way to run Magpie yourself: one computer or server with Docker, a script that
> asks a few questions, and three containers (the app, its PostgreSQL database and a nightly backup). For a setup
> built from source and deployed with Kamal, see [DEPLOYMENT.md](DEPLOYMENT.md).

Magpie is open source under the AGPL ([LICENSE](../LICENSE)). Your copy is yours: nothing is sent to Bunker41 Inc.
The name and logo aren't covered by the license ([TRADEMARKS.md](../TRADEMARKS.md)); running Magpie unchanged for your
own organization is fine.

## What you need

* A computer or server with [Docker](https://docs.docker.com/engine/install/) and its Compose plugin (Docker Desktop
  includes both), on Intel/AMD or ARM, with 2 GB of memory or more.
* For people outside your network: a domain name (e.g. `inventory.example.com`) whose DNS points at the server, with
  ports 80 and 443 reaching it. Magpie gets and renews its own HTTPS certificate.
* An SMTP server for email: your email provider's, or a sending service such as Postmark, Mailgun or Amazon SES.
  Invitations and password resets are emailed, so without one nobody else can join.

## Install

```sh
curl -fsSLO https://raw.githubusercontent.com/Bunker41-Inc/magpie-inventory/main/self-hosting/install.sh
less install.sh   # it's short: read what it does
bash install.sh
```

It asks:

1. **How people reach it.** At a domain with automatic HTTPS (the usual choice); through a web server or proxy you
   already run (Caddy, nginx, Traefik), which handles HTTPS and forwards to a port on this machine; or over plain HTTP
   on your own computer or network, to try it out.
2. **Who runs it:** your organization's name, shown in the footer and emails, and the address people write to for
   help.
3. **Email:** your SMTP server, port, username, password and the address mail comes from. You can leave it for later.

It makes a `magpie` folder holding `compose.yaml`, `.env` (your answers and secrets generated for this copy) and
`backup.sh`, starts Magpie, and prints its address. Open it and create your account: the first account sets the copy
up, and after that people join when someone invites them (Settings › People).

Every answer can be given ahead as an environment variable, for a run with no questions; the top of `install.sh`
lists them.

## The folder

| File | What it is |
|---|---|
| `.env` | Your settings and this copy's secrets. **Keep a copy somewhere safe**: without its secrets, the backups can't be restored. Change a setting, then run `docker compose up -d`. |
| `compose.yaml` | The three containers. `compose.https.yaml` adds port 443 when Magpie handles HTTPS itself. |
| `backup.sh` | The nightly backup (below). |
| `backups/` | The backups. |

The database and uploaded files are Docker volumes (`magpie_db`, `magpie_storage`), not files in the folder.

Commands, from the folder:

```sh
docker compose up -d                            # start, or apply a change to .env
docker compose pull && docker compose up -d     # update to the newest release (it migrates the database itself)
docker compose logs -f app                      # see what it's doing
docker compose down                             # stop (your data stays in the volumes)
```

`MAGPIE_IMAGE` in `.env` names the image. It follows `latest`; to stay on a release, set it to e.g.
`ghcr.io/bunker41-inc/magpie-inventory:1.2`.

## Settings

The usual ones are in `.env` already. [DEPLOYMENT.md §2](DEPLOYMENT.md#2-secrets-and-environment-variables) lists them
all. A few worth knowing:

| Setting | What it does |
|---|---|
| `OPEN_SIGNUP=1` | Lets anyone who reaches the address create an account, not just the people you invite. |
| `BRAND_NAME`, `BRAND_SHORT_NAME` | Renames it everywhere it's shown. A changed version you publish needs a name of its own ([TRADEMARKS.md](../TRADEMARKS.md)). |
| `SOURCE_CODE_URL` | The "Source code" link. If you change the code and other people use your copy, point it at your changed source: the AGPL asks you to offer it to them. |
| `LEGAL_PAGES=1` | Shows Terms of Service and a Privacy Policy, and asks people to agree when they sign up. They're written for magpieinventory.com (`app/views/legal`, `LEGAL_*`): have your own reviewed first. Off by default. |
| `ACTIVE_STORAGE_SERVICE`, `S3_*` | Keeps uploaded files in S3-compatible storage instead of the volume. |

## Backups

Every night at 08:30 UTC the `backup` container saves a dump of the database
(`backups/magpie_inventory_production-YYYY-MM-DD.dump`) and a snapshot of the uploaded files
(`backups/storage-YYYY-MM-DD`), keeping 14 days of each. `docker compose exec backup bash /backup.sh now` makes one
straight away.

A backup on the same machine doesn't survive losing the machine: copy `backups/` and `.env` somewhere else regularly
(another server, a NAS, a cloud bucket).

To restore, from the folder, with the dump and snapshot of the same day:

```sh
docker compose stop app backup
docker compose exec db dropdb -U magpie magpie_inventory_production
docker compose exec db createdb -U magpie magpie_inventory_production
docker compose exec -T db pg_restore -U magpie -d magpie_inventory_production --no-owner \
  < backups/magpie_inventory_production-2026-12-01.dump
docker compose run --rm --no-deps -v ./backups/storage-2026-12-01:/snapshot:ro --entrypoint cp app -r /snapshot/. /rails/storage/
docker compose up -d
```

Try it once before you need it, on a spare machine. To move to a new server, install Docker there, copy the folder
(with `.env` and `backups/`), restore as above, and point the domain at the new server.

## Removing it

`docker compose down -v` from the folder stops Magpie and **deletes its database and files**; then delete the folder.
Keep a backup first if you might want the data.
