#!/usr/bin/env bash
set -Eeuo pipefail

app_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
runtime="$(mktemp -d)"
project="smoke-runwisp-${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-1}-$$"
password="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"

# A copy keeps the test away from a real .env, config/, and backups/.
cp -R "$app_dir/compose.yaml" "$app_dir/config" \
  "$app_dir/backup.sh" "$app_dir/restore.sh" "$runtime/"
sed -e 's/^RUNWISP_PORT=.*/RUNWISP_PORT=0/' \
  -e "s/^RUNWISP_PASSWORD=.*/RUNWISP_PASSWORD=$password/" \
  -e "s/^RUNWISP_DATA_VOLUME=.*/RUNWISP_DATA_VOLUME=$project-data/" \
  "$app_dir/.env.example" > "$runtime/.env"
export COMPOSE_PROJECT_NAME="$project"
cd "$runtime"

cleanup() {
  status=$?
  trap - EXIT INT TERM
  set +e
  docker compose ps --all
  docker compose logs --no-color --timestamps --tail=300
  # Files the container wrote belong to its root user, so it deletes them.
  docker compose run --rm --no-deps -T --entrypoint find runwisp \
    /etc/runwisp -mindepth 1 -delete
  docker compose down --volumes --remove-orphans --timeout 30
  cd /
  rm -rf "$runtime"
  exit "$status"
}
trap 'echo "Check failed on line $LINENO: $BASH_COMMAND" >&2' ERR
trap cleanup EXIT
trap 'exit 130' INT TERM

fail() {
  echo "$1" >&2
  exit 1
}
runwisp() {
  docker compose exec -T runwisp runwisp "$@"
}
# Over the network API with a password login, not over the local socket.
remote() {
  docker compose exec -T runwisp runwisp "$@" --url http://127.0.0.1:9477
}
wait_healthy() {
  docker compose up --detach --wait --wait-timeout 120
}

docker compose config --quiet
docker compose pull
wait_healthy

published="$(docker compose port runwisp 9477)"
[[ "$published" == 127.0.0.1:* ]] || fail "Unexpected published address: $published"

curl --fail --silent --show-error --retry 10 --retry-all-errors --retry-delay 1 \
  --max-time 10 --output /dev/null "http://$published/health"
code="$(curl --silent --max-time 10 --output /dev/null --write-out '%{http_code}' \
  "http://$published/api/tasks")"
[[ "$code" == 401 ]] || fail "The API answered $code without a password"
if remote status --password wrong-password >/dev/null 2>&1; then
  fail "A wrong password was accepted"
fi

# The shipped task is loaded, and a config change applies without a restart.
grep -q disk-space <<<"$(runwisp list --json)"
cat >> config/runwisp.toml <<'TOML'

[tasks.smoke-ok]
run = "echo smoke-output-$((40 + 2))"

[tasks.smoke-fail]
run = "echo smoke-stderr >&2; exit 7"

[tasks.smoke-cron]
cron = "* * * * *"
run = "echo smoke-scheduled"
TOML
runwisp reload

grep -q smoke-output-42 <<<"$(remote run smoke-ok)"
exit_code=0
remote run smoke-fail >/dev/null 2>&1 || exit_code=$?
[[ "$exit_code" == 7 ]] || fail "The failing task reported exit code $exit_code, not 7"
grep -q smoke-stderr <<<"$(runwisp logs smoke-fail 2>&1)"

scheduled=""
for _ in $(seq 1 45); do
  scheduled="$(runwisp logs smoke-cron 2>/dev/null || true)"
  [[ "$scheduled" == *smoke-scheduled* ]] && break
  sleep 2
done
[[ "$scheduled" == *smoke-scheduled* ]] || fail "The cron schedule did not fire"

# Lose both the volume and the configuration, then bring them back.
bash ./backup.sh
archive="$(find "$PWD/backups" -name 'runwisp-*.tar.gz')"
[[ "$(stat -c %a "$archive")" == 600 ]] || fail "The backup is readable by other users"
docker compose down --volumes --timeout 30
cp "$app_dir/config/runwisp.toml" config/runwisp.toml
wait_healthy
if runwisp logs smoke-ok >/dev/null 2>&1; then
  fail "The data survived the removal, so the restore would prove nothing"
fi

tar -czf invalid.tar.gz compose.yaml
if bash ./restore.sh invalid.tar.gz; then
  fail "An archive that is not a RunWisp backup was accepted"
fi

if ! restore_out="$(bash ./restore.sh "$archive")"; then
  fail "A valid backup could not be restored"
fi
[[ "$restore_out" == *"Backup created:"* ]] || fail "restore.sh did not save a safety backup"
[[ "$restore_out" == *"Backup restored from: $archive"* ]] || fail "restore.sh did not report success"
wait_healthy
[[ -n "$(docker compose ps --status running --quiet runwisp)" ]] ||
  fail "restore.sh did not restart a running instance"
grep -q smoke-output-42 <<<"$(runwisp logs smoke-ok)"
grep -q smoke-stderr <<<"$(runwisp logs smoke-fail 2>&1)"
grep -q smoke-output-42 <<<"$(remote run smoke-ok)"

# A failed or interrupted restore must leave the current data and service state alone.
cat >> config/runwisp.toml <<'TOML'

[tasks.smoke-after-restore]
run = "echo after-restore-marker"
TOML
runwisp reload
grep -q after-restore-marker <<<"$(remote run smoke-after-restore)"

head -c 512 "$archive" > truncated.tar.gz
if bash ./restore.sh truncated.tar.gz; then
  fail "A truncated archive was accepted"
fi
wait_healthy
grep -q after-restore-marker <<<"$(remote run smoke-after-restore)"
[[ -n "$(docker compose ps --status running --quiet runwisp)" ]] ||
  fail "A failed restore left a running instance stopped"

python3 - <<'PY'
import io
import tarfile

with tarfile.open("interrupted.tar.gz", "w:gz") as archive:
    entries = [
        ("etc/runwisp", b"not-a-directory\n"),
        ("etc/runwisp/runwisp.toml", b"staged\n"),
        ("var/lib/runwisp/runwisp.db", b"staged\n"),
    ]
    for name, data in entries:
        info = tarfile.TarInfo(name)
        info.size = len(data)
        archive.addfile(info, io.BytesIO(data))
PY
if bash ./restore.sh interrupted.tar.gz; then
  fail "A partially extractable archive was accepted"
fi
wait_healthy
grep -q after-restore-marker <<<"$(remote run smoke-after-restore)"
[[ -n "$(docker compose ps --status running --quiet runwisp)" ]] ||
  fail "An interrupted restore left a running instance stopped"

# A stopped instance stays stopped through backup and restore.
docker compose stop runwisp
if ! restore_out="$(bash ./restore.sh "$archive")"; then
  fail "A valid backup could not be restored while stopped"
fi
[[ "$restore_out" == *"Backup restored from: $archive"* ]] || fail "restore.sh did not report success while stopped"
[[ -z "$(docker compose ps --status running --quiet)" ]] ||
  fail "restore.sh started a stopped instance"
docker compose start runwisp
wait_healthy
grep -q smoke-output-42 <<<"$(runwisp logs smoke-ok)"

docker compose stop runwisp
bash ./backup.sh
[[ -z "$(docker compose ps --status running --quiet)" ]] ||
  fail "backup.sh started a stopped instance"

echo "RunWisp smoke test passed on $published"
