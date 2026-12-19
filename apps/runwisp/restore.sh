#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || ! -f "$1" ]]; then
  echo "Usage: $0 path/to/runwisp-backup.tar.gz" >&2
  exit 2
fi

archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "${BASH_SOURCE[0]}")"

if ! gzip -t "$archive" || ! entries="$(tar -tzf "$archive")" ||
  ! grep -qx 'etc/runwisp/runwisp.toml' <<<"$entries" ||
  ! grep -qx 'var/lib/runwisp/runwisp.db' <<<"$entries" ||
  grep -qvE '^(etc/runwisp|var/lib/runwisp)(/|$)' <<<"$entries" ||
  grep -qE '(^|/)\.\.(/|$)' <<<"$entries"; then
  echo "Not a RunWisp backup: $archive" >&2
  exit 1
fi
if ! verbose="$(tar -tvzf "$archive")" || grep -qE '^[^d-]' <<<"$verbose"; then
  echo "Not a RunWisp backup: $archive (unsupported entry type)" >&2
  exit 1
fi

was_running="$(docker compose ps --status running --status restarting --quiet runwisp)"
if [[ -n "$was_running" ]]; then
  echo "RunWisp is running and will be started again after the restore"
else
  echo "RunWisp is stopped and will remain stopped after the restore"
fi

stopped=0
cleanup() {
  status=$?
  if [[ "$stopped" -eq 1 && -n "$was_running" ]]; then
    echo "Restoring the previous service state: starting RunWisp" >&2
    if ! docker compose start runwisp >/dev/null; then
      echo "Could not start RunWisp; start it with: docker compose start runwisp" >&2
      status=1
    fi
  fi
  exit "$status"
}
trap cleanup EXIT

echo "Saving a safety backup of the current state first"
if ! safety="$(bash ./backup.sh)"; then
  echo "Could not create the safety backup; nothing was changed" >&2
  exit 1
fi
printf '%s\n' "$safety"

docker compose stop runwisp
stopped=1

docker compose run --rm --no-deps -T --entrypoint sh runwisp -c '
set -eu
stage="/tmp/runwisp-restore.$$"
cfg_target="/etc/runwisp"
data_target="/var/lib/runwisp"
cfg_in="$cfg_target/.restore-incoming.$$"
data_in="$data_target/.restore-incoming.$$"
cfg_old="$cfg_target/.restore-old.$$"
data_old="$data_target/.restore-old.$$"
cfg_new_started=0
data_new_started=0
success=0

clean_target_new() {
  target="$1"
  old="$2"
  oldbase="${old##*/}"
  for item in "$target"/* "$target"/.[!.]* "$target"/..?*; do
    [ -e "$item" ] || [ -L "$item" ] || continue
    base="${item##*/}"
    [ "$base" = "$oldbase" ] && continue
    case "$base" in .restore-incoming.*|.restore-old.*) continue;; esac
    rm -rf "$item"
  done
}

restore_target_old() {
  target="$1"
  old="$2"
  for item in "$old"/* "$old"/.[!.]* "$old"/..?*; do
    [ -e "$item" ] || [ -L "$item" ] || continue
    mv "$item" "$target"/
  done
  rmdir "$old" 2>/dev/null || true
}

rollback() {
  set +e
  if [ "$cfg_new_started" -eq 1 ]; then clean_target_new "$cfg_target" "$cfg_old"; fi
  restore_target_old "$cfg_target" "$cfg_old"
  if [ "$data_new_started" -eq 1 ]; then clean_target_new "$data_target" "$data_old"; fi
  restore_target_old "$data_target" "$data_old"
  rm -rf "$cfg_in" "$data_in" "$stage"
  echo "Restore did not complete; the previous files were kept" >&2
}

on_exit() {
  code=$?
  trap - EXIT
  if [ "$success" -ne 1 ]; then rollback; fi
  rm -rf "$cfg_in" "$data_in" "$stage"
  if [ "$success" -eq 1 ]; then rm -rf "$cfg_old" "$data_old" || true; fi
  exit "$code"
}
trap on_exit EXIT
trap "exit 1" HUP INT TERM

mkdir -p "$stage"
tar -C "$stage" -xzf -
[ -f "$stage/etc/runwisp/runwisp.toml" ]
[ -f "$stage/var/lib/runwisp/runwisp.db" ]

rm -rf "$cfg_in" "$data_in" "$cfg_old" "$data_old"
mkdir -p "$cfg_in" "$data_in" "$cfg_old" "$data_old"
cp -a "$stage/etc/runwisp/." "$cfg_in/"
cp -a "$stage/var/lib/runwisp/." "$data_in/"
[ -f "$cfg_in/runwisp.toml" ]
[ -f "$data_in/runwisp.db" ]

for item in "$cfg_target"/* "$cfg_target"/.[!.]* "$cfg_target"/..?*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  base="${item##*/}"
  case "$base" in .restore-incoming.*|.restore-old.*) continue;; esac
  mv "$item" "$cfg_old"/
done
cfg_new_started=1
for item in "$cfg_in"/* "$cfg_in"/.[!.]* "$cfg_in"/..?*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  mv "$item" "$cfg_target"/
done
rmdir "$cfg_in"

for item in "$data_target"/* "$data_target"/.[!.]* "$data_target"/..?*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  base="${item##*/}"
  case "$base" in .restore-incoming.*|.restore-old.*) continue;; esac
  mv "$item" "$data_old"/
done
data_new_started=1
for item in "$data_in"/* "$data_in"/.[!.]* "$data_in"/..?*; do
  [ -e "$item" ] || [ -L "$item" ] || continue
  mv "$item" "$data_target"/
done
rmdir "$data_in"

success=1
echo "Staged files validated and swapped into place"
' < "$archive"

stopped=0
if [[ -n "$was_running" ]]; then
  docker compose start runwisp >/dev/null
  echo "RunWisp was running before the restore and was started again"
else
  echo "RunWisp was stopped before the restore and remains stopped"
fi

echo "Backup restored from: $archive"
