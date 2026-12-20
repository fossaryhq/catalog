#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/umami-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar" >&2
  exit 2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$script_dir"
env_file="${FOSSARY_ENV_FILE:-$script_dir/.env}"
if [[ ! -e "$env_file" ]]; then
  echo "Missing $env_file" >&2
  exit 2
fi
set -a
# shellcheck disable=SC1091
. "$env_file"
set +a
compose=(docker compose --env-file "$env_file")

db_volume="${UMAMI_DB_VOLUME:-umami-database}"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

# Validate the whole archive before touching anything: expected members only,
# no absolute paths, no traversal, no symlinks or other special files.
if ! entries="$(tar -tf "$archive")"; then
  echo "Not a Umami backup: $archive" >&2
  exit 1
fi
if ! grep -qx 'database.sql.gz' <<<"$entries" || ! grep -qx 'configuration.env' <<<"$entries" || ! grep -qx 'compose.yaml' <<<"$entries"; then
  echo "Not a Umami backup: $archive" >&2
  exit 1
fi
if grep -qvE '^(database\.sql\.gz|configuration\.env|compose\.yaml)$' <<<"$entries"; then
  echo "Not a Umami backup: $archive (unexpected member)" >&2
  exit 1
fi
if ! verbose="$(tar -tvf "$archive")" || grep -qE '^[^d-]' <<<"$verbose"; then
  echo "Not a Umami backup: $archive (unsupported entry type)" >&2
  exit 1
fi

tar -C "$staging" -xf "$archive" database.sql.gz configuration.env compose.yaml

# Preserve the state that will be irreversibly replaced.
bash "$script_dir/backup.sh"
"${compose[@]}" down --remove-orphans --timeout 60
docker volume rm --force "$db_volume" >/dev/null

"${compose[@]}" up --detach --wait --wait-timeout 300 db
gunzip -c "$staging/database.sql.gz" | "${compose[@]}" exec -T db psql --set ON_ERROR_STOP=1 --dbname="${UMAMI_DB_NAME:-umami}" --username="${UMAMI_DB_USER:-umami}"
"${compose[@]}" up --detach --wait --wait-timeout 300 umami

echo "Backup restored from: $archive"
echo "The archived configuration.env was not activated. Compare it with .env and keep Umami at the archived version until the restore is verified."
