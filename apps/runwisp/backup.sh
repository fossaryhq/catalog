#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
umask 077

backup_dir="${RUNWISP_BACKUP_DIR:-./backups}"
mkdir -p "$backup_dir"
archive="$backup_dir/runwisp-$(date -u +%Y%m%dT%H%M%S.%NZ).tar.gz"

was_running="$(docker compose ps --status running --status restarting --quiet runwisp)"
finish() {
  status=$?
  rm -f "$archive.partial"
  if [[ -n "$was_running" ]]; then
    docker compose start runwisp >/dev/null || status=1
  fi
  exit "$status"
}
trap finish EXIT

# SQLite runs in WAL mode, so the files are only consistent while stopped.
docker compose stop runwisp
docker compose run --rm --no-deps -T --entrypoint tar runwisp \
  -C / -czf - \
  --exclude var/lib/runwisp/runwisp.sock \
  --exclude var/lib/runwisp/daemon.pid \
  etc/runwisp var/lib/runwisp > "$archive.partial"
gzip -t "$archive.partial"
mv "$archive.partial" "$archive"

echo "Backup created: $archive"
