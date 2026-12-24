#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-shlink-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
export SHLINK_PORT=0 SHLINK_WEB_PORT=0
export SHLINK_API_KEY="$(openssl rand -hex 32)"
export SHLINK_DB_PASSWORD="$(openssl rand -hex 24)"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env" SHLINK_BACKUP_DIR="$scratch/backups"
export SHLINK_DB_VOLUME="$project-database"
cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
for key in SHLINK_PORT SHLINK_WEB_PORT SHLINK_API_KEY SHLINK_DB_PASSWORD SHLINK_BACKUP_DIR SHLINK_DB_VOLUME; do
  printf '%s=%q\n' "$key" "${!key}" >> "$FOSSARY_ENV_FILE"
done
compose=(docker compose --project-name "$project" --env-file "$FOSSARY_ENV_FILE" --file "$app_dir/compose.yaml")
cleanup() {
  status=$?
  trap - EXIT INT TERM
  set +e
  "${compose[@]}" ps --all
  "${compose[@]}" logs --no-color --timestamps --tail=200
  "${compose[@]}" down --volumes --remove-orphans --timeout 30
  rm -rf "$scratch"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
trap 'echo "Check failed on line $LINENO: $BASH_COMMAND" >&2' ERR
"${compose[@]}" config --quiet
"${compose[@]}" pull --quiet
"${compose[@]}" up -d --wait --wait-timeout "${SMOKE_WAIT_TIMEOUT:-300}"

url() {
  local address
  address="$("${compose[@]}" port "$1" 8080)"
  [[ "$address" == 127.0.0.1:* ]]
  printf 'http://%s' "$address"
}
api() {
  curl --fail --silent --show-error -H "X-Api-Key: $SHLINK_API_KEY" -H 'Content-Type: application/json' "$@"
}
redirects_to_target() {
  curl --silent --output /dev/null --write-out '%{http_code} %{redirect_url}' "$(url shlink)/smoke" |
    grep -qx '302 https://example.com/fossary-smoke'
}

api "$(url shlink)/rest/v3/short-urls" -d '{"longUrl":"https://example.com/fossary-smoke","customSlug":"smoke","findIfExists":false}' >/dev/null
redirects_to_target
[[ "$(curl --silent --output /dev/null --write-out '%{http_code}' "$(url shlink)/rest/v3/short-urls")" == 401 ]]
curl --fail --silent "$(url web)/" | grep -qi shlink

bash "$app_dir/backup.sh"
archive="$(find "$SHLINK_BACKUP_DIR" -maxdepth 1 -name 'shlink-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
[[ "$(curl --silent --output /dev/null --write-out '%{http_code}' "$(url shlink)/smoke")" == 404 ]]
tar -cf "$scratch/incomplete.tar" --files-from /dev/null
if bash "$app_dir/restore.sh" "$scratch/incomplete.tar"; then
  echo 'Incomplete backup accepted' >&2
  exit 1
fi
bash "$app_dir/restore.sh" "$archive"
[[ "$(sha256sum "$archive")" == "$original_hash" ]]
redirects_to_target
api "$(url shlink)/rest/v3/short-urls/smoke" | grep -q 'fossary-smoke'
echo "Shlink health, redirect, API key, web client, backup and restore passed on $(uname -m)"
