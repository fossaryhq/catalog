#!/usr/bin/env bash
set -Eeuo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="${COMPOSE_PROJECT_NAME:-smoke-ghost-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$}"
backup_dir="$(mktemp -d)"
work_dir="$(mktemp -d)"

export GHOST_PORT=0
export GHOST_URL=http://localhost:2368
export GHOST_DB_PASSWORD="SmokeMysql${project//[^A-Za-z0-9]/}"
export GHOST_DB_ROOT_PASSWORD="SmokeRoot${project//[^A-Za-z0-9]/}"
export GHOST_DB_VOLUME="${project}-database"
export GHOST_CONTENT_VOLUME="${project}-content"
export GHOST_STAFF_DEVICE_VERIFICATION=false
export COMPOSE_PROJECT_NAME="$project"
export GHOST_BACKUP_DIR="$backup_dir"
export FOSSARY_ENV_FILE=/dev/null

compose=(docker compose --project-name "$project" --env-file "$app_dir/.env.example" --file "$app_dir/compose.yaml")

cleanup() {
  status=$?
  trap - EXIT INT TERM
  set +e
  "${compose[@]}" ps --all
  "${compose[@]}" logs --no-color --timestamps --tail=300
  "${compose[@]}" down --volumes --remove-orphans --timeout 60
  rm -rf "$backup_dir" "$work_dir"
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
published="$("${compose[@]}" port ghost 2368)"
case "$published" in
  127.0.0.1:[0-9]*) ;;
  *) echo "Unexpected published address: $published" >&2; exit 1 ;;
esac
base="http://${published}"

curl --fail --silent --show-error \
  --retry 20 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  "${base}/" | grep --quiet "Ghost"

owner_email="smoke@example.com"
owner_password="Smoke!Aa1-2026-Z9xK"

# The first owner is created through the same setup endpoint the admin UI uses.
curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -H 'Content-Type: application/json' \
  --data "{\"setup\":[{\"name\":\"Smoke Owner\",\"email\":\"${owner_email}\",\"password\":\"${owner_password}\",\"blogTitle\":\"Smoke Ghost\"}]}" \
  "${base}/ghost/api/admin/authentication/setup/" >/dev/null

# Device verification is disabled in the smoke environment, so password sign-in
# returns an admin session cookie without needing an SMTP server.
curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -c "$work_dir/cookies" \
  -H 'Content-Type: application/json' \
  --data "{\"username\":\"${owner_email}\",\"password\":\"${owner_password}\"}" \
  "${base}/ghost/api/admin/session/" >/dev/null

python3 - "$work_dir/post.json" <<'PY'
import json, sys
lexical = {
    "root": {
        "children": [
            {
                "type": "paragraph",
                "children": [
                    {"type": "text", "text": "Smoke post published through the Ghost Admin API.",
                     "format": 0, "style": "", "detail": 0, "mode": "normal", "version": 1}
                ],
                "direction": "ltr", "format": "", "indent": 0, "textFormat": 0,
                "textStyle": "", "version": 1
            }
        ],
        "direction": "ltr", "format": "", "indent": 0, "type": "root", "version": 1
    }
}
payload = {"posts": [{"title": "Smoke Post", "slug": "smoke-post", "status": "published",
                      "custom_excerpt": "A smoke post.", "lexical": json.dumps(lexical)}]}
open(sys.argv[1], "w").write(json.dumps(payload))
PY

post_id="$(curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -b "$work_dir/cookies" \
  -H 'Content-Type: application/json' \
  --data @"$work_dir/post.json" \
  "${base}/ghost/api/admin/posts/" \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); pid=d["posts"][0]["id"]; assert pid; print(pid)')"

curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  "${base}/smoke-post/" | grep --quiet "Smoke Post"

# Restore must bring back both MySQL rows and the content volume.
bash "$app_dir/backup.sh"
archives=("$backup_dir"/ghost-*.tar)
test -f "${archives[0]}"
test "$(stat -c %a "${archives[0]}")" = "600"

# The ephemeral host port can change when backup.sh restarts the container.
published="$("${compose[@]}" port ghost 2368)"
base="http://${published}"
curl --fail --silent --show-error \
  --retry 20 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  "${base}/" >/dev/null
curl --fail --silent --show-error \
  --connect-timeout 3 --max-time 30 \
  -b "$work_dir/cookies" -X DELETE \
  "${base}/ghost/api/admin/posts/${post_id}/" >/dev/null
code="$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' "${base}/smoke-post/")"
test "$code" = "404"

bash "$app_dir/restore.sh" "${archives[0]}"

# The restored instance serves the post created before the backup; the host
# port is ephemeral, so resolve it again after restore recreated containers.
published="$("${compose[@]}" port ghost 2368)"
base="http://${published}"
curl --fail --silent --show-error \
  --retry 15 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  "${base}/smoke-post/" | grep --quiet "Smoke Post"
curl --fail --silent --show-error \
  --retry 10 --retry-all-errors --retry-delay 3 \
  --connect-timeout 3 --max-time 30 \
  "${base}/" | grep --quiet "Smoke Ghost"
"${compose[@]}" exec -T db sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" exec mysql --user="$MYSQL_USER" --batch --skip-column-names "$MYSQL_DATABASE" -e "SELECT slug FROM posts WHERE slug = '\''smoke-post'\'';"' | grep --quiet "smoke-post"

echo "Ghost smoke test passed on $base"
