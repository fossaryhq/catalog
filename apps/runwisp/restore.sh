#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/runwisp-backup.tar.gz" >&2
  exit 2
fi

archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "${BASH_SOURCE[0]}")"

if ! entries="$(tar -tzf "$archive")" ||
  ! grep -qx 'etc/runwisp/runwisp.toml' <<<"$entries" ||
  ! grep -qx 'var/lib/runwisp/runwisp.db' <<<"$entries" ||
  grep -qvE '^(etc/runwisp|var/lib/runwisp)(/|$)' <<<"$entries" ||
  grep -qE '(^|/)\.\.(/|$)' <<<"$entries"; then
  echo "Not a RunWisp backup: $archive" >&2
  exit 1
fi

was_running="$(docker compose ps --status running --status restarting --quiet runwisp)"

echo "Saving the current state first"
bash ./backup.sh

docker compose stop runwisp
docker compose run --rm --no-deps -T --entrypoint sh runwisp -c '
  set -e
  find /etc/runwisp /var/lib/runwisp -mindepth 1 -delete
  tar -C / -xzf -
' < "$archive"

if [[ -n "$was_running" ]]; then
  docker compose start runwisp
fi

echo "Backup restored from: $archive"
