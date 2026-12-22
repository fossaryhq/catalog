#!/usr/bin/env bash
set -Eeuo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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

backup_dir="${GHOST_BACKUP_DIR:-$script_dir/backups}"
timestamp="$(date -u +%Y%m%dT%H%M%S.%NZ)"
staging="$(mktemp -d)"
ghost_stopped=false
cleanup() {
  status=$?
  if [[ "$ghost_stopped" == true ]]; then
    "${compose[@]}" start ghost >/dev/null || true
    ghost_stopped=false
  fi
  rm -rf "$staging"
  exit "$status"
}
trap cleanup EXIT INT TERM
mkdir -p "$backup_dir"

# Ghost keeps posts, members and settings in MySQL and themes, images and files
# in the content volume. Stop Ghost so neither changes during the dump and
# archive. The archived .env is part of the state because it holds both
# database passwords.
"${compose[@]}" stop ghost
ghost_stopped=true
"${compose[@]}" exec -T db sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" exec mysqldump --single-transaction --quick --routines --triggers --no-tablespaces --user="$MYSQL_USER" "$MYSQL_DATABASE"' | gzip > "$staging/database.sql.gz"
# Dereference symlinks such as the bundled source theme so the archive holds
# regular files only and restore can reject links without losing themes.
"${compose[@]}" run --rm --no-deps -T --entrypoint sh ghost -c 'tar --dereference -C /var/lib/ghost/content -cf - .' | gzip > "$staging/content.tar.gz"
cp -- "$env_file" "$staging/configuration.env"
cp -- compose.yaml "$staging/compose.yaml"

archive="$backup_dir/ghost-${timestamp}.tar"
tar -C "$staging" -cf "$archive" database.sql.gz content.tar.gz configuration.env compose.yaml
chmod 600 "$archive"
echo "Backup created: $archive"
echo "This archive holds all posts, members, uploads and database passwords; encrypt it and copy it off the server."
