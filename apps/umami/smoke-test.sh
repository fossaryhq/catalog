#!/usr/bin/env bash
set -Eeuo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="${COMPOSE_PROJECT_NAME:-smoke-umami-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$}"
backup_dir="$(mktemp -d)"

export UMAMI_PORT=0
export APP_SECRET="SmokeSecret${project//[^A-Za-z0-9]/}"
# Umami accepts only 64 hex digits here; anything else leaves 2FA unavailable.
export TWO_FACTOR_ENCRYPTION_KEY="$(openssl rand -hex 32)"
export UMAMI_DB_PASSWORD="SmokePostgres${project//[^A-Za-z0-9]/}"
export UMAMI_DB_VOLUME="${project}-database"
export COMPOSE_PROJECT_NAME="$project"
export UMAMI_BACKUP_DIR="$backup_dir"
export FOSSARY_ENV_FILE=/dev/null

compose=(docker compose --project-name "$project" --env-file "$app_dir/.env.example" --file "$app_dir/compose.yaml")

cleanup() {
  status=$?
  trap - EXIT INT TERM
  set +e
  "${compose[@]}" ps --all
  "${compose[@]}" logs --no-color --timestamps --tail=300
  "${compose[@]}" down --volumes --remove-orphans --timeout 60
  rm -rf "$backup_dir"
  exit "$status"
}
# Every failed check names itself: `grep --quiet` and `test` say nothing, and all
# the CI log would keep of them is an exit code.
trap 'echo "Check failed on line $LINENO: $BASH_COMMAND" >&2' ERR
trap cleanup EXIT
trap 'exit 130' INT TERM

"${compose[@]}" config --quiet
"${compose[@]}" pull
"${compose[@]}" up --detach --wait --wait-timeout 600
published="$("${compose[@]}" port umami 3000)"
case "$published" in
  127.0.0.1:[0-9]*) ;;
  *) echo "Unexpected published address: $published" >&2; exit 1 ;;
esac
base="http://${published}"

# The heartbeat answers only after the database connection and the migrations
# the container runs at startup have completed.
curl --fail --silent --show-error \
  --retry 20 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  "${base}/api/heartbeat" | grep -E --quiet '"ok"[[:space:]]*:[[:space:]]*true'

# The login form is the first page an unauthenticated visitor gets.
curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  "${base}/login" | grep --quiet -i "umami"

# The seeded administrator signs in through the API; Umami asks for a password
# change on first login, which the response must report.
token="$(curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -H 'Content-Type: application/json' \
  --data '{"username":"admin","password":"umami"}' \
  "${base}/api/auth/login" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d.get("token"), d; assert d.get("user", {}).get("passwordChangeRequired") is True, d; print(d["token"])')"

# A website record is created through the same API the dashboard uses.
website_id="$(curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -H 'Content-Type: application/json' \
  -H "Authorization: Bearer ${token}" \
  --data '{"name":"Smoke Website","domain":"smoke.example.com"}' \
  "${base}/api/websites" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); wid=d.get("id") or (d.get("website") or {}).get("id"); assert wid, d; print(wid)')"

# The tracker script websites embed must be served.
curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  "${base}/script.js" | grep --quiet -i "website"

# Restore must bring back PostgreSQL contents, not merely restart the service.
"${compose[@]}" exec -T db psql --username=umami --dbname=umami \
  --command='CREATE TABLE fossary_restore_check (id integer);' >/dev/null
bash "$app_dir/backup.sh"
archives=("$backup_dir"/umami-*.tar)
test -f "${archives[0]}"
test "$(stat -c %a "${archives[0]}")" = "600"
"${compose[@]}" exec -T db psql --username=umami --dbname=umami \
  --command='DROP TABLE fossary_restore_check;' >/dev/null
bash "$app_dir/restore.sh" "${archives[0]}"
"${compose[@]}" exec -T db psql --username=umami --dbname=umami --tuples-only \
  --command="SELECT to_regclass('public.fossary_restore_check');" | grep --quiet fossary_restore_check

# The restored instance still serves the website created before the backup.
# The published host port is ephemeral (0), so resolve it again after the
# restore recreated the containers.
published="$("${compose[@]}" port umami 3000)"
base="http://${published}"
curl --fail --silent --show-error \
  --retry 10 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  -H "Authorization: Bearer ${token}" \
  "${base}/api/websites/${website_id}" >/dev/null

echo "Umami smoke test passed on $base"
