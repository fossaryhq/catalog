#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-wakapi-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
export WAKAPI_PORT=0 WAKAPI_ALLOW_SIGNUP=true
export WAKAPI_PASSWORD_SALT="$(openssl rand -hex 32)"
export WAKAPI_COOKIE_KEY="$(openssl rand -base64 32)"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env" WAKAPI_BACKUP_DIR="$scratch/backups"
export WAKAPI_DATA_VOLUME="$project-data"
write_env() {
  cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
  for key in WAKAPI_PORT WAKAPI_ALLOW_SIGNUP WAKAPI_PASSWORD_SALT WAKAPI_COOKIE_KEY WAKAPI_BACKUP_DIR WAKAPI_DATA_VOLUME; do
    printf '%s=%q\n' "$key" "${!key}" >> "$FOSSARY_ENV_FILE"
  done
}
write_env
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
address="$("${compose[@]}" port wakapi 3000)"
[[ "$address" == 127.0.0.1:* ]]
base="http://$address"
[[ "$(curl --fail --silent --show-error "$base/api/health")" == $'app=1\ndb=1' ]]
python3 "$app_dir/smoke-api.py" "$base" seed "$scratch/state.json"

# Registration is closed by default after the first account exists.
export WAKAPI_ALLOW_SIGNUP=false
write_env
"${compose[@]}" up -d --wait --wait-timeout 300
address="$("${compose[@]}" port wakapi 3000)"
base="http://$address"
python3 "$app_dir/smoke-api.py" "$base" closed "$scratch/state.json"

bash "$app_dir/backup.sh"
archive="$(find "$WAKAPI_BACKUP_DIR" -maxdepth 1 -name 'wakapi-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
address="$("${compose[@]}" port wakapi 3000)"
base="http://$address"
python3 "$app_dir/smoke-api.py" "$base" gone "$scratch/state.json"
tar -cf "$scratch/incomplete.tar" --files-from /dev/null
if bash "$app_dir/restore.sh" "$scratch/incomplete.tar"; then
  echo 'Incomplete backup accepted' >&2
  exit 1
fi
bash "$app_dir/restore.sh" "$archive"
[[ "$(sha256sum "$archive")" == "$original_hash" ]]
address="$("${compose[@]}" port wakapi 3000)"
base="http://$address"
python3 "$app_dir/smoke-api.py" "$base" verify "$scratch/state.json"

# Backup while stopped must keep the service stopped.
"${compose[@]}" stop wakapi
bash "$app_dir/backup.sh"
container_id="$("${compose[@]}" ps --all --quiet wakapi)"
[[ "$(docker inspect --format '{{.State.Running}}' "$container_id")" == false ]]
echo "Wakapi health, setup, closed registration, API, backup and restore passed on $(uname -m)"
