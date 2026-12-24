#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/shlink-backup.tar" >&2
  exit 2
fi
archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir"
env_file="${FOSSARY_ENV_FILE:-$script_dir/.env}"
[[ -f "$env_file" ]] || { echo "Missing $env_file" >&2; exit 2; }
set -a
# shellcheck disable=SC1091
. "$env_file"
set +a
compose=(docker compose --env-file "$env_file")
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

# Validate the complete payload before stopping or replacing anything.
tar -C "$staging" -xf "$archive" database.sql.gz configuration.env compose.yaml
for file in database.sql.gz configuration.env compose.yaml; do
  [[ -s "$staging/$file" && ! -L "$staging/$file" ]] || { echo "Invalid backup member: $file" >&2; exit 1; }
done
gzip -t "$staging/database.sql.gz"

# Preserve the state that will be replaced.
bash "$script_dir/backup.sh"
"${compose[@]}" stop shlink
"${compose[@]}" up --detach --wait --wait-timeout 300 database
gunzip -c "$staging/database.sql.gz" | "${compose[@]}" exec -T database psql --set ON_ERROR_STOP=1 --single-transaction --username=shlink --dbname=shlink >/dev/null
"${compose[@]}" up --detach --wait --wait-timeout 300 shlink web
echo "Backup restored from: $archive"
echo "The archived configuration.env was not activated. Compare it with .env and keep the archived Shlink version until the restore is verified."
