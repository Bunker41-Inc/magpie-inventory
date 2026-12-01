#!/usr/bin/env bash
# Installs Magpie with Docker Compose. It asks a few questions, then makes a folder holding compose.yaml (taken from
# the Magpie image, so it matches that release), .env (your answers and newly generated secrets) and backup.sh, and
# offers to start it. It changes nothing outside that folder. docs/SELF_HOSTING.md walks through it.
#
#   curl -fsSLO https://raw.githubusercontent.com/Bunker41-Inc/magpie-inventory/main/self-hosting/install.sh
#   bash install.sh
#
# Any answer can be given ahead as an environment variable; MAGPIE_YES=1 asks nothing and uses the defaults:
#   MAGPIE_DIR             folder to make (./magpie)
#   MAGPIE_IMAGE           image (ghcr.io/bunker41-inc/magpie-inventory:latest); MAGPIE_PULL=0 uses one already here
#   MAGPIE_MODE            https, proxy or http (see below)
#   MAGPIE_ADDRESS         the domain name (https, proxy) or the address people type (http)
#   MAGPIE_PORT            the port on this machine (proxy, http)
#   MAGPIE_ORG             who runs this copy, shown in the footer and emails
#   MAGPIE_SUPPORT_EMAIL   where people write for help
#   MAGPIE_SMTP_ADDRESS, MAGPIE_SMTP_PORT, MAGPIE_SMTP_USERNAME, MAGPIE_SMTP_PASSWORD, MAGPIE_MAIL_FROM
#   MAGPIE_START           y or n: start it at the end
set -euo pipefail

DIR="${MAGPIE_DIR:-magpie}"
IMAGE="${MAGPIE_IMAGE:-ghcr.io/bunker41-inc/magpie-inventory:latest}"
YES="${MAGPIE_YES:-0}"

# The answers: whatever the environment gives, and ask fills in the rest.
MAGPIE_MODE="${MAGPIE_MODE:-}"
MAGPIE_ADDRESS="${MAGPIE_ADDRESS:-}"
MAGPIE_PORT="${MAGPIE_PORT:-}"
MAGPIE_ORG="${MAGPIE_ORG:-}"
MAGPIE_SUPPORT_EMAIL="${MAGPIE_SUPPORT_EMAIL:-}"
MAGPIE_SMTP_ADDRESS="${MAGPIE_SMTP_ADDRESS:-}"
MAGPIE_SMTP_PORT="${MAGPIE_SMTP_PORT:-}"
MAGPIE_SMTP_USERNAME="${MAGPIE_SMTP_USERNAME:-}"
MAGPIE_SMTP_PASSWORD="${MAGPIE_SMTP_PASSWORD:-}"
MAGPIE_MAIL_FROM="${MAGPIE_MAIL_FROM:-}"
MAGPIE_START="${MAGPIE_START:-}"

say() { printf '%s\n' "$*"; }
fail() { printf '\nStopped: %s\n' "$*" >&2; exit 1; }

# ask VAR "Question" [default]: keeps a value given ahead in the environment, otherwise asks on the terminal (so
# `curl … | bash` works too) and falls back to the default.
ask() {
  local var="$1" question="$2" default="${3:-}" answer=""
  [ -n "${!var:-}" ] && return 0
  if [ "$YES" = 1 ]; then printf -v "$var" '%s' "$default"; return 0; fi
  [ -n "$default" ] && question="$question [$default]"
  read -r -p "$question: " answer < /dev/tty || true
  printf -v "$var" '%s' "${answer:-$default}"
}

# Like ask, without showing what's typed.
ask_secret() {
  local var="$1" question="$2" answer=""
  [ -n "${!var:-}" ] && return 0
  [ "$YES" = 1 ] && return 0
  read -r -s -p "$question: " answer < /dev/tty || true
  printf '\n'
  printf -v "$var" '%s' "$answer"
}

# Like ask, for an answer that can't be blank.
require() {
  local var="$1" tries=0
  ask "$@"
  while [ -z "${!var:-}" ]; do
    [ "$YES" = 1 ] && fail "$var is needed (set it, or leave out MAGPIE_YES to be asked)."
    tries=$((tries + 1))
    [ "$tries" -ge 3 ] && fail "no answer for: $2"
    ask "$@"
  done
}

# A domain or address without a scheme, path or port: "https://Inventory.example.com/" -> "inventory.example.com".
bare_host() { local h="${1#*://}"; h="${h%%/*}"; h="${h%%:*}"; printf '%s' "$h" | tr '[:upper:]' '[:lower:]'; }

rand_hex() { od -An -N"$1" -tx1 /dev/urandom | tr -d ' \n'; }

# A value for .env: single-quoted, so nothing in it ($, #, spaces) is interpreted. .env can't hold a ' in one.
quote() {
  case "$2" in *"'"*) fail "the $1 contains a ' character, which .env can't hold. Run again with a different value, or edit .env afterwards." ;; esac
  printf "'%s'" "$2"
}

say "Magpie: install with Docker Compose"
say ""

command -v docker > /dev/null 2>&1 ||
  fail "Docker isn't installed. Install Docker Engine (https://docs.docker.com/engine/install/) or Docker Desktop, then run this again."
docker compose version > /dev/null 2>&1 ||
  fail "Docker Compose isn't available as \`docker compose\`. Install the Compose plugin (https://docs.docker.com/compose/install/), then run this again."
docker info > /dev/null 2>&1 ||
  fail "Docker is installed but isn't running, or this user can't use it. Start Docker, or run this with sudo, then run this again."
[ -e "$DIR/.env" ] &&
  fail "$DIR already holds a Magpie installation. To update it: cd $DIR && docker compose pull && docker compose up -d"

if [ "${MAGPIE_PULL:-1}" = 1 ]; then
  say "Downloading $IMAGE ..."
  docker pull "$IMAGE" || fail "couldn't download $IMAGE."
fi
docker image inspect "$IMAGE" > /dev/null 2>&1 || fail "the image $IMAGE isn't on this machine."

say ""
say "How will people reach it?"
say "  1) At a domain name pointing at this server, with HTTPS set up automatically (recommended)"
say "  2) Through a web server or proxy you already run, which handles HTTPS"
say "  3) Over plain HTTP on this computer or your local network, to try it out"
ask MAGPIE_MODE "Choose 1, 2 or 3" "1"
case "$MAGPIE_MODE" in
  1 | https) MODE=https ;;
  2 | proxy) MODE=proxy ;;
  3 | http) MODE=http ;;
  *) fail "choose 1, 2 or 3." ;;
esac

COMPOSE_FILE=compose.yaml
FORCE_SSL=true
APP_HOSTS=""
TLS_DOMAIN=""
case "$MODE" in
  https)
    say ""
    say "The domain's DNS (an A or AAAA record) must point at this server, and ports 80 and 443 must reach it."
    require MAGPIE_ADDRESS "Domain name, e.g. inventory.example.com"
    APP_HOST="$(bare_host "$MAGPIE_ADDRESS")"
    TLS_DOMAIN="$APP_HOST"
    HTTP_BIND=80
    COMPOSE_FILE=compose.yaml:compose.https.yaml
    URL="https://$APP_HOST"
    ;;
  proxy)
    say ""
    require MAGPIE_ADDRESS "Domain name your web server serves it at, e.g. inventory.example.com"
    ask MAGPIE_PORT "Port on this machine for your web server to forward to" "8080"
    APP_HOST="$(bare_host "$MAGPIE_ADDRESS")"
    HTTP_BIND="127.0.0.1:$MAGPIE_PORT"
    URL="https://$APP_HOST"
    ;;
  http)
    say ""
    say "Fine for trying it out, but sign-ins cross the network unencrypted, and phone cameras only scan over HTTPS"
    say "(or on this computer, at localhost)."
    ask MAGPIE_ADDRESS "Address people will type: this machine's name or IP address" "localhost"
    ask MAGPIE_PORT "Port" "8080"
    APP_HOSTS="$(bare_host "$MAGPIE_ADDRESS")"
    APP_HOST="$APP_HOSTS"
    [ "$MAGPIE_PORT" = 80 ] || APP_HOST="$APP_HOST:$MAGPIE_PORT"
    HTTP_BIND="$MAGPIE_PORT"
    FORCE_SSL=false
    URL="http://$APP_HOST"
    ;;
esac

say ""
say "Who runs this copy? It's named in the footer and in emails."
ask MAGPIE_ORG "Your organization's name"
require MAGPIE_SUPPORT_EMAIL "Email address people should write to for help"

say ""
say "Magpie emails invitations, password resets and alerts through an SMTP server: your email provider's, or a"
say "sending service's (Postmark, Mailgun, Amazon SES and others). Without one, nobody can be invited."
ask MAGPIE_SMTP_ADDRESS "SMTP server (leave blank to add it to .env later)"
if [ -n "$MAGPIE_SMTP_ADDRESS" ]; then
  ask MAGPIE_SMTP_PORT "SMTP port" "587"
  ask MAGPIE_SMTP_USERNAME "SMTP username"
  ask_secret MAGPIE_SMTP_PASSWORD "SMTP password"
  case "$MODE" in http) from_default="Magpie <$MAGPIE_SUPPORT_EMAIL>" ;; *) from_default="Magpie <no-reply@$APP_HOST>" ;; esac
  ask MAGPIE_MAIL_FROM "Send email from" "$from_default"
fi

say ""
say "Setting up $DIR ..."
mkdir -p "$DIR/backups"

# compose.yaml and backup.sh come from the image, so they match the release it runs.
cid="$(docker create "$IMAGE")"
trap 'docker rm -f "$cid" > /dev/null 2>&1 || true' EXIT
for file in self-hosting/compose.yaml:compose.yaml self-hosting/compose.https.yaml:compose.https.yaml \
  config/backup/pg-backup.sh:backup.sh; do
  docker cp "$cid:/rails/${file%%:*}" "$DIR/${file#*:}" > /dev/null 2>&1 ||
    fail "$IMAGE has no ${file%%:*}: is it a Magpie image from release 1.0.0 or later?"
done
docker rm "$cid" > /dev/null
trap - EXIT

umask 077
{
  say "# Magpie's settings, written by install.sh on $(date -u +%Y-%m-%d). After changing one: docker compose up -d"
  say "# What each one does: docs/SELF_HOSTING.md and docs/DEPLOYMENT.md §2 in Magpie's repository."
  say "#"
  say "# Keep this file private, and keep a copy somewhere other than this machine: without the secrets at the bottom,"
  say "# your backups can't be restored (some of the data in them is encrypted with these keys)."
  say ""
  say "MAGPIE_IMAGE=$(quote image "$IMAGE")"
  say "COMPOSE_FILE=$COMPOSE_FILE"
  say "HTTP_BIND=$HTTP_BIND"
  say ""
  say "# Where it's reached"
  say "APP_HOST=$(quote address "$APP_HOST")"
  [ -n "$APP_HOSTS" ] && say "APP_HOSTS=$(quote address "$APP_HOSTS")"
  [ -n "$TLS_DOMAIN" ] && say "TLS_DOMAIN=$(quote domain "$TLS_DOMAIN")"
  if [ "$FORCE_SSL" = false ]; then
    say "FORCE_SSL=false"
    say "ASSUME_SSL=false"
  fi
  say ""
  say "# Who runs it (BRAND_NAME and BRAND_SHORT_NAME rename it; see TRADEMARKS.md)"
  [ -n "$MAGPIE_ORG" ] && say "BRAND_LEGAL_ENTITY=$(quote "organization's name" "$MAGPIE_ORG")"
  say "BRAND_SUPPORT_EMAIL=$(quote "support email" "$MAGPIE_SUPPORT_EMAIL")"
  say "BRAND_MAKER=''"
  say ""
  say "# Email"
  if [ -n "$MAGPIE_SMTP_ADDRESS" ]; then
    say "SMTP_ADDRESS=$(quote "SMTP server" "$MAGPIE_SMTP_ADDRESS")"
    say "SMTP_PORT=$(quote "SMTP port" "$MAGPIE_SMTP_PORT")"
    [ -n "$MAGPIE_SMTP_USERNAME" ] && say "SMTP_USERNAME=$(quote "SMTP username" "$MAGPIE_SMTP_USERNAME")"
    [ -n "$MAGPIE_SMTP_PASSWORD" ] && say "SMTP_PASSWORD=$(quote "SMTP password" "$MAGPIE_SMTP_PASSWORD")"
    say "BRAND_MAILER_FROM=$(quote "from address" "$MAGPIE_MAIL_FROM")"
  else
    say "# SMTP_ADDRESS=smtp.example.com"
    say "# SMTP_PORT=587"
    say "# SMTP_USERNAME="
    say "# SMTP_PASSWORD="
    say "# BRAND_MAILER_FROM='Magpie <no-reply@example.com>'"
  fi
  say ""
  say "# Secrets, made for this copy. Never share them, and never change them once it's in use."
  say "SECRET_KEY_BASE=$(rand_hex 64)"
  say "ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY=$(rand_hex 32)"
  say "ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY=$(rand_hex 32)"
  say "ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT=$(rand_hex 32)"
  say "POSTGRES_PASSWORD=$(rand_hex 24)"
} > "$DIR/.env"
umask 022

say "Wrote $DIR/compose.yaml, $DIR/.env and $DIR/backup.sh."
say ""
ask MAGPIE_START "Start Magpie now? (y/n)" "y"
case "$MAGPIE_START" in
  y* | Y*) ;;
  *)
    say "When you're ready: cd $DIR && docker compose up -d"
    exit 0
    ;;
esac

(cd "$DIR" && docker compose up -d)
say "Waiting for it to start (the first start sets up the database) ..."
status=starting
for _ in $(seq 1 60); do
  app="$(cd "$DIR" && docker compose ps -q app)"
  status="$(docker inspect -f '{{.State.Health.Status}}' "$app" 2> /dev/null || echo starting)"
  [ "$status" = healthy ] && break
  sleep 5
done
[ "$status" = healthy ] ||
  fail "it hasn't started after five minutes. See why with: cd $DIR && docker compose logs app"

say ""
say "Magpie is running: $URL"
say ""
say "Open it now and create your account. The first account sets this copy up; after that, people join when"
say "someone invites them."
[ "$MODE" = https ] && say "The HTTPS certificate is fetched on the first visit, which can take a few seconds."
[ "$MODE" = proxy ] && say "Point your web server at http://$HTTP_BIND, for https://$APP_HOST."
[ -z "$MAGPIE_SMTP_ADDRESS" ] && say "Add your SMTP server to $DIR/.env, then run: cd $DIR && docker compose up -d"
say ""
say "  Settings:  $DIR/.env (keep a copy somewhere safe)"
say "  Backups:   $DIR/backups, every night (copy them somewhere safe too)"
say "  Update:    cd $DIR && docker compose pull && docker compose up -d"
