#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-grafana-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
export GRAFANA_PORT=0
export GRAFANA_PUBLIC_URL="https://grafana.example.test"
export GRAFANA_ADMIN_USER=admin
export GRAFANA_ADMIN_PASSWORD="$(openssl rand -hex 24)"
export GRAFANA_SECRET_KEY="$(openssl rand -hex 32)"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env" GRAFANA_BACKUP_DIR="$scratch/backups"
export GRAFANA_DATA_VOLUME="$project-data"
cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
for key in GRAFANA_PORT GRAFANA_PUBLIC_URL GRAFANA_ADMIN_USER GRAFANA_ADMIN_PASSWORD GRAFANA_SECRET_KEY GRAFANA_BACKUP_DIR GRAFANA_DATA_VOLUME; do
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
base_url() { echo "http://$("${compose[@]}" port grafana 3000)"; }
"${compose[@]}" config --quiet
"${compose[@]}" pull --quiet
"${compose[@]}" up -d --wait --wait-timeout "${SMOKE_WAIT_TIMEOUT:-300}"
address="$("${compose[@]}" port grafana 3000)"
[[ "$address" == 127.0.0.1:* ]]
base="http://$address"
health="$(curl --fail --silent --show-error "$base/api/health")"
grep -Eq '"database":[[:space:]]*"ok"' <<<"$health"
# The compose file's settings reached the process.
"${compose[@]}" exec -T grafana printenv GF_SERVER_ROOT_URL | grep -Fxq "$GRAFANA_PUBLIC_URL"
"${compose[@]}" exec -T grafana printenv GF_PLUGINS_PREINSTALL_DISABLED | grep -Fxq "true"
"${compose[@]}" exec -T grafana printenv GF_USERS_ALLOW_SIGN_UP | grep -Fxq "false"
python3 - "$scratch/state.json" <<'PY'
import json, os, sys
json.dump({"username": os.environ["GRAFANA_ADMIN_USER"], "password": os.environ["GRAFANA_ADMIN_PASSWORD"]}, open(sys.argv[1], "w"))
PY
python3 "$app_dir/smoke-api.py" "$base" seed "$scratch/state.json"

bash "$app_dir/backup.sh"
archive="$(find "$GRAFANA_BACKUP_DIR" -maxdepth 1 -name 'grafana-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
# A fresh volume: the data is gone (the smoke dashboard no longer exists).
python3 "$app_dir/smoke-api.py" "$(base_url)" gone "$scratch/state.json"
tar -cf "$scratch/incomplete.tar" --files-from /dev/null
if bash "$app_dir/restore.sh" "$scratch/incomplete.tar"; then
  echo 'Incomplete backup accepted' >&2
  exit 1
fi
bash "$app_dir/restore.sh" "$archive"
[[ "$(sha256sum "$archive")" == "$original_hash" ]]
python3 "$app_dir/smoke-api.py" "$(base_url)" verify "$scratch/state.json"

# Backup while stopped must keep the service stopped.
"${compose[@]}" stop grafana
bash "$app_dir/backup.sh"
container_id="$("${compose[@]}" ps --all --quiet grafana)"
[[ "$(docker inspect --format '{{.State.Running}}' "$container_id")" == false ]]
echo "grafana health, initial administrator, API dashboard, backup and restore passed on $(uname -m)"
