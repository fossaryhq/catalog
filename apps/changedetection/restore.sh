#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/changedetection-backup.tar.gz" >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
if [[ -z ${CHANGEDETECTION_DATA_VOLUME:-} && -f "$script_dir/.env" ]]; then
  CHANGEDETECTION_DATA_VOLUME="$(sed -n 's/^CHANGEDETECTION_DATA_VOLUME=//p' "$script_dir/.env")"
fi
volume="${CHANGEDETECTION_DATA_VOLUME:-changedetection-data}"
[[ "$volume" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]+$ ]] || { echo "Invalid volume name" >&2; exit 2; }

cd "$script_dir"
bash "$script_dir/backup.sh"
docker compose stop changedetection
restart_container() {
  docker compose start changedetection >/dev/null
}
trap restart_container EXIT

docker run --rm \
  -v "${volume}:/target" \
  -v "${archive}:/backup.tar.gz:ro" \
  alpine:3.22 \
  sh -c 'find /target -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + && tar -C /target -xzf /backup.tar.gz'

echo "Backup restored from: $archive"
