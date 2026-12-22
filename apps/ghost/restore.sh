#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/ghost-YYYYMMDDTHHMMSS.NNNNNNNNNZ.tar" >&2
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
db_volume="${GHOST_DB_VOLUME:-ghost-database}"
content_volume="${GHOST_CONTENT_VOLUME:-ghost-content}"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

# Validate the whole archive before touching any volume: only the four expected
# regular files/directories, no absolute paths and no links.
while IFS= read -r line; do
  case "${line:0:1}" in
    -|d) ;;
    *) echo "Unsupported archive entry: $line" >&2; exit 1 ;;
  esac
done < <(tar -tvf "$archive")
if tar -tf "$archive" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
  echo "Archive contains an unsafe path" >&2
  exit 1
fi
tar -C "$staging" -xf "$archive" database.sql.gz content.tar.gz configuration.env compose.yaml
gzip -t "$staging/database.sql.gz"
gzip -t "$staging/content.tar.gz"
while IFS= read -r line; do
  case "${line:0:1}" in
    -|d) ;;
    *) echo "Unsupported content archive entry: $line" >&2; exit 1 ;;
  esac
done < <(gunzip -c "$staging/content.tar.gz" | tar -tvf -)
if gunzip -c "$staging/content.tar.gz" | tar -tf - | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
  echo "Content archive contains an unsafe path" >&2
  exit 1
fi
gunzip -c "$staging/content.tar.gz" > "$staging/content.tar"

# Preserve the state that will be irreversibly replaced.
bash "$script_dir/backup.sh"
"${compose[@]}" down --remove-orphans --timeout 60
docker volume rm --force "$db_volume" "$content_volume" >/dev/null
"${compose[@]}" up --detach --wait --wait-timeout 300 db
gunzip -c "$staging/database.sql.gz" | "${compose[@]}" exec -T db sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" exec mysql --user="$MYSQL_USER" "$MYSQL_DATABASE"'
"${compose[@]}" run --rm --no-deps -T --entrypoint sh ghost -c 'find /var/lib/ghost/content -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + && tar -C /var/lib/ghost/content -xf - && chown -R node:node /var/lib/ghost/content' < "$staging/content.tar"
"${compose[@]}" up --detach --wait --wait-timeout 300 ghost
echo "Backup restored from: $archive"
echo "The archived configuration.env was not activated. Compare it with .env and keep Ghost at the archived version until the restore is verified."
