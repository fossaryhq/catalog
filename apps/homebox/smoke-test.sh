#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-homebox-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
export HOMEBOX_PORT=0 HOMEBOX_ALLOW_REGISTRATION=true
export HOMEBOX_API_KEY_PEPPER="$(openssl rand -hex 32)"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env" HOMEBOX_BACKUP_DIR="$scratch/backups"
export HOMEBOX_DATA_VOLUME="$project-data"
password="$(openssl rand -hex 24)"
write_env() {
  cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
  for key in HOMEBOX_PORT HOMEBOX_ALLOW_REGISTRATION HOMEBOX_API_KEY_PEPPER HOMEBOX_BACKUP_DIR HOMEBOX_DATA_VOLUME; do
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
api() {
  local address
  address="$("${compose[@]}" port homebox 7745)"
  [[ "$address" == 127.0.0.1:* ]]
  python3 "$app_dir/smoke-api.py" "http://$address" "$1" "$password"
}
api seed

# Registration is closed again once the first account exists.
export HOMEBOX_ALLOW_REGISTRATION=false
write_env
"${compose[@]}" up -d --wait --wait-timeout 300
api closed

bash "$app_dir/backup.sh"
archive="$(find "$HOMEBOX_BACKUP_DIR" -maxdepth 1 -name 'homebox-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
api gone
tar -cf "$scratch/incomplete.tar" --files-from /dev/null
if bash "$app_dir/restore.sh" "$scratch/incomplete.tar"; then
  echo 'Incomplete backup accepted' >&2
  exit 1
fi
bash "$app_dir/restore.sh" "$archive"
[[ "$(sha256sum "$archive")" == "$original_hash" ]]
api verify

# Backup while stopped must keep the service stopped.
"${compose[@]}" stop homebox
bash "$app_dir/backup.sh"
container_id="$("${compose[@]}" ps --all --quiet homebox)"
[[ "$(docker inspect --format '{{.State.Running}}' "$container_id")" == false ]]
echo "Homebox health, registration and its closing, inventory API, backup and restore passed on $(uname -m)"
