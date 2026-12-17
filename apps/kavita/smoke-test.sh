#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-kavita-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env"
export KAVITA_PORT=0 KAVITA_LIBRARY_PATH="$scratch/library" KAVITA_CONFIG_VOLUME="$project-config" KAVITA_BACKUP_DIR="$scratch/backups"
write_env() {
  cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
  for key in KAVITA_PORT KAVITA_LIBRARY_PATH KAVITA_CONFIG_VOLUME KAVITA_BACKUP_DIR; do
    printf '%s=%q\n' "$key" "${!key}" >> "$FOSSARY_ENV_FILE"
  done
}
write_env
python3 "$app_dir/smoke-api.py" fixture "$KAVITA_LIBRARY_PATH"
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
address="$("${compose[@]}" port kavita 5000)"
[[ "$address" == 127.0.0.1:* ]]
base="http://$address"
[[ "$(curl --fail --silent --show-error "$base/api/health")" == "Ok" ]]
python3 "$app_dir/smoke-api.py" seed "$base" "$scratch/state.json"

bash "$app_dir/backup.sh"
archive="$(find "$KAVITA_BACKUP_DIR" -maxdepth 1 -name 'kavita-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
address="$("${compose[@]}" port kavita 5000)"
base="http://$address"
python3 "$app_dir/smoke-api.py" gone "$base" "$scratch/state.json"
tar -cf "$scratch/incomplete.tar" --files-from /dev/null
if bash "$app_dir/restore.sh" "$scratch/incomplete.tar"; then
  echo 'Incomplete backup accepted' >&2
  exit 1
fi
bash "$app_dir/restore.sh" "$archive"
[[ "$(sha256sum "$archive")" == "$original_hash" ]]
address="$("${compose[@]}" port kavita 5000)"
base="http://$address"
python3 "$app_dir/smoke-api.py" verify "$base" "$scratch/state.json"

# Backup while stopped must keep the service stopped.
"${compose[@]}" stop kavita
bash "$app_dir/backup.sh"
container_id="$("${compose[@]}" ps --all --quiet kavita)"
[[ "$(docker inspect --format '{{.State.Running}}' "$container_id")" == false ]]
echo "Kavita health, first-admin setup, library scan, backup and restore passed on $(uname -m)"
