#!/usr/bin/env bash
set -euo pipefail
umask 077

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir"

if [[ -z ${CHANGEDETECTION_DATA_VOLUME:-} && -f "$script_dir/.env" ]]; then
  CHANGEDETECTION_DATA_VOLUME="$(sed -n 's/^CHANGEDETECTION_DATA_VOLUME=//p' "$script_dir/.env")"
fi
volume="${CHANGEDETECTION_DATA_VOLUME:-changedetection-data}"
[[ "$volume" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]+$ ]] || { echo "Invalid volume name" >&2; exit 2; }
backup_dir="${CHANGEDETECTION_BACKUP_DIR:-$script_dir/backups}"
timestamp="$(date -u +%Y%m%dT%H%M%S.%NZ)"

mkdir -p "$backup_dir"

docker compose stop changedetection
restart_container() {
  docker compose start changedetection >/dev/null
}
trap restart_container EXIT

docker run --rm \
  -v "${volume}:/source:ro" \
  -v "${backup_dir}:/backup" \
  alpine:3.22 \
  tar -C /source -czf "/backup/changedetection-${timestamp}.tar.gz" .

echo "Backup created: $backup_dir/changedetection-${timestamp}.tar.gz"
