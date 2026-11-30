#!/bin/bash
# Every night at 08:30 UTC (3:30 or 4:30 am Eastern): dumps magpie_inventory_production
# into /backups, then snapshots the Active Storage files from /storage (the app's storage, mounted read-only), keeping
# 14 days of each. The cache, queue and cable databases aren't dumped: a restore recreates them empty (losing only
# jobs that hadn't run yet).
# It's the magpie-backup accessory (config/deploy.yml), whose PG* variables point pg_dump at magpie-db.
# `bash /backup.sh now` makes one straight away.
set -uo pipefail

KEEP_DAYS=14

backup_database() {
  local file="/backups/magpie_inventory_production-$(date -u +%Y-%m-%d).dump"
  if pg_dump --format=custom --file="$file.partial"; then
    mv "$file.partial" "$file"
    echo "$(date -u +%FT%TZ) saved $file ($(du -h "$file" | cut -f1))"
    find /backups -name 'magpie_inventory_production-*.dump' -mtime +$((KEEP_DAYS - 1)) -delete
  else
    rm -f "$file.partial"
    echo "$(date -u +%FT%TZ) database backup failed" >&2
    return 1
  fi
}

# Each night is a full copy, /backups/storage-YYYY-MM-DD, to restore alongside that night's dump. Files that haven't
# changed are hard links into the night before, so 14 nights take about the space of one. Active Storage never
# rewrites a file, so a file already in the snapshot is kept, never copied over: writing into it would change every
# night that links to it.
backup_storage() {
  local snapshot="/backups/storage-$(date -u +%Y-%m-%d)"
  local work="$snapshot.partial"
  local previous
  previous="$(find /backups -maxdepth 1 -type d -name 'storage-????-??-??' | sort | tail -n 1)"
  rm -rf "$work"
  if copy_storage "$previous" "$work"; then
    rm -rf "$snapshot"
    mv "$work" "$snapshot"
    echo "$(date -u +%FT%TZ) saved $snapshot ($(find "$snapshot" -type f | wc -l) files, $(du -sh "$snapshot" | cut -f1))"
    find /backups -maxdepth 1 -type d -name 'storage-????-??-??' | sort | head -n -$KEEP_DAYS | xargs -r rm -rf
  else
    rm -rf "$work"
    echo "$(date -u +%FT%TZ) storage backup failed" >&2
    return 1
  fi
}

# Makes $2 a copy of /storage, starting from hard links to the snapshot $1 when there is one.
copy_storage() {
  local previous="$1" work="$2"
  if [ -n "$previous" ]; then cp -al "$previous" "$work" || return; else mkdir "$work" || return; fi
  # Drop what's gone from /storage, then add what's new.
  (cd "$work" && find . -type f -print0 | while IFS= read -r -d '' file; do
    [ -e "/storage/$file" ] || rm -f "$file"
  done) || return
  find "$work" -mindepth 1 -type d -empty -delete || return
  cp -a --update=none /storage/. "$work/"
}

backup() {
  local status=0
  backup_database || status=1
  backup_storage || status=1
  return $status
}

if [ "${1:-}" = "now" ]; then
  backup
  exit
fi

# Sleeping in the background so `docker stop` doesn't wait out the timeout.
trap 'exit 0' TERM INT
while true; do
  sleep $(( (8 * 3600 + 1800 - $(date -u +%s) % 86400 + 86400) % 86400 )) & wait $!
  backup
  sleep 60 & wait $!
done
