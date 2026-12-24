#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$script_dir"
env_file="${FOSSARY_ENV_FILE:-$script_dir/.env}"
[[ -f "$env_file" ]] || { echo "Missing $env_file" >&2; exit 2; }
set -a
# shellcheck disable=SC1091
. "$env_file"
set +a
compose=(docker compose --env-file "$env_file")
backup_dir="${SHLINK_BACKUP_DIR:-$script_dir/backups}"
staging="$(mktemp -d)"
stopped=false
cleanup() {
  status=$?
  trap - EXIT INT TERM
  if [[ "$stopped" == true ]]; then "${compose[@]}" start shlink >/dev/null || true; fi
  rm -rf "$staging"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
mkdir -p "$backup_dir"

# Links, visits, domains and API keys all live in PostgreSQL. The application is
# stopped so no redirect writes a visit during the dump.
was_running="$("${compose[@]}" ps --status running --quiet shlink)"
if [[ -n "$was_running" ]]; then
  "${compose[@]}" stop shlink
  stopped=true
fi
"${compose[@]}" exec -T database pg_dump --clean --if-exists --username=shlink --dbname=shlink | gzip > "$staging/database.sql.gz"
cp -- "$env_file" "$staging/configuration.env"
cp -- compose.yaml "$staging/compose.yaml"

archive="$backup_dir/shlink-$(date -u +%Y%m%dT%H%M%S.%NZ).tar"
tar -C "$staging" -cf "$archive" database.sql.gz configuration.env compose.yaml
chmod 600 "$archive"
echo "Backup created: $archive"
echo "The archive contains every link, visit, API key and deployment secret. Encrypt it and copy it off-server."
