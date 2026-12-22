#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="smoke-linkding-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
export COMPOSE_PROJECT_NAME="$project"
export LINKDING_PORT=0
export LINKDING_PUBLIC_URL="https://linkding.example.test"
export LINKDING_SUPERUSER_NAME=admin
export LINKDING_SUPERUSER_PASSWORD="$(openssl rand -hex 24)"
scratch="$(mktemp -d)"
export FOSSARY_ENV_FILE="$scratch/.env" LINKDING_BACKUP_DIR="$scratch/backups"
export LINKDING_DATA_VOLUME="$project-data"
cp "$app_dir/.env.example" "$FOSSARY_ENV_FILE"
for key in LINKDING_PORT LINKDING_PUBLIC_URL LINKDING_SUPERUSER_NAME LINKDING_SUPERUSER_PASSWORD LINKDING_BACKUP_DIR LINKDING_DATA_VOLUME; do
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
base_url() { echo "http://$("${compose[@]}" port linkding 9090)"; }
"${compose[@]}" config --quiet
"${compose[@]}" pull --quiet
"${compose[@]}" up -d --wait --wait-timeout "${SMOKE_WAIT_TIMEOUT:-300}"
address="$("${compose[@]}" port linkding 9090)"
[[ "$address" == 127.0.0.1:* ]]
base="http://$address"
health="$(curl --fail --silent --show-error "$base/health")"
grep -Eq '"status":[[:space:]]*"healthy"' <<<"$health"
# The compose file's trusted-origin setting reached the process.
"${compose[@]}" exec -T linkding printenv LD_CSRF_TRUSTED_ORIGINS | grep -Fxq "$LINKDING_PUBLIC_URL"

# The first account comes from the environment; create an API token for it.
token="$("${compose[@]}" exec -T linkding python manage.py shell -c "
from django.contrib.auth.models import User
from bookmarks.models import ApiToken
print('TOKEN=' + ApiToken.objects.create(user=User.objects.get(username='admin'), name='smoke').key)
" | tr -d '\r' | sed -n 's/^TOKEN=//p' | tail -n 1)"
[[ -n "$token" ]]
python3 - "$scratch/state.json" "$token" <<PY
import json, os, sys
json.dump({"token": sys.argv[2], "username": "admin", "password": os.environ["LINKDING_SUPERUSER_PASSWORD"],
           "origin": os.environ["LINKDING_PUBLIC_URL"]}, open(sys.argv[1], "w"))
PY
python3 "$app_dir/smoke-api.py" "$base" seed "$scratch/state.json"

bash "$app_dir/backup.sh"
archive="$(find "$LINKDING_BACKUP_DIR" -maxdepth 1 -name 'linkding-*.tar' -print -quit)"
[[ -n "$archive" && "$(stat -c %a "$archive")" == 600 ]]
original_hash="$(sha256sum "$archive")"
"${compose[@]}" down --volumes --remove-orphans
"${compose[@]}" up -d --wait --wait-timeout 300
# A fresh volume: the data is gone (the old token no longer exists).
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
"${compose[@]}" stop linkding
bash "$app_dir/backup.sh"
container_id="$("${compose[@]}" ps --all --quiet linkding)"
[[ "$(docker inspect --format '{{.State.Running}}' "$container_id")" == false ]]
echo "linkding health, first account, API, trusted origins, backup and restore passed on $(uname -m)"
