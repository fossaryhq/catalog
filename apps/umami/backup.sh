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

backup_dir="${UMAMI_BACKUP_DIR:-$script_dir/backups}"
timestamp="$(date -u +%Y%m%dT%H%M%S.%NZ)"
staging="$(mktemp -d)"
umami_stopped=false
cleanup() {
  status=$?
  if [[ "$umami_stopped" == true ]]; then
    "${compose[@]}" start umami >/dev/null || true
  fi
  rm -rf "$staging"
  exit "$status"
}
trap cleanup EXIT INT TERM
mkdir -p "$backup_dir"

# Umami keeps websites, accounts, sessions and every collected event in
# PostgreSQL, so one consistent dump is the whole state (secrets included via
# the archived .env). The application is stopped first so no tracker writes
# during the dump.
"${compose[@]}" stop umami
umami_stopped=true
"${compose[@]}" exec -T db pg_dump --clean --if-exists --dbname="${UMAMI_DB_NAME:-umami}" --username="${UMAMI_DB_USER:-umami}" | gzip > "$staging/database.sql.gz"
cp -- "$env_file" "$staging/configuration.env"
cp -- compose.yaml "$staging/compose.yaml"

archive="$backup_dir/umami-${timestamp}.tar"
tar -C "$staging" -cf "$archive" database.sql.gz configuration.env compose.yaml
chmod 600 "$archive"
echo "Backup created: $archive"
echo "This archive holds every account, website statistic and secret; encrypt it and copy it off the server."
