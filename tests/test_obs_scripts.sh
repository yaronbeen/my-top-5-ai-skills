#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SNAPSHOT="$ROOT/skills/obs-back-to-default/scripts/snapshot.sh"
RESTORE="$ROOT/skills/obs-back-to-default/scripts/restore.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILURES=0

fail_regression() {
  printf 'FAIL: %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

OBS_CLOSED_BIN="$TMP/obs-closed-bin"
OBS_OPEN_BIN="$TMP/obs-open-bin"
mkdir -p "$OBS_CLOSED_BIN" "$OBS_OPEN_BIN"
cat > "$OBS_CLOSED_BIN/pgrep" <<'SH'
#!/usr/bin/env bash
exit 1
SH
cat > "$OBS_OPEN_BIN/pgrep" <<'SH'
#!/usr/bin/env bash
exit 0
SH
chmod +x "$OBS_CLOSED_BIN/pgrep" "$OBS_OPEN_BIN/pgrep"
PATH="$OBS_CLOSED_BIN:$PATH"

CONFIG="$TMP/config/obs-studio"
BACKUP="$TMP/private-backup"
mkdir -p "$CONFIG/basic/scenes" "$CONFIG/basic/profiles/YouTube"
printf '%s\n' '{"scene":"known-good"}' > "$CONFIG/basic/scenes/Main.json"
printf '%s\n' 'OutputCX=1920' > "$CONFIG/basic/profiles/YouTube/basic.ini"
printf '%s\n' 'FirstRun=false' > "$CONFIG/global.ini"
printf '%s\n' '{"key":"must-not-be-backed-up"}' > "$CONFIG/basic/profiles/YouTube/service.json"

OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  bash "$SNAPSHOT"

test -f "$BACKUP/current/scene.json"
test -f "$BACKUP/current/profile.ini"
test -f "$BACKUP/current/global.ini"
test ! -e "$BACKUP/current/service.json"

printf '%s\n' '{"scene":"broken"}' > "$CONFIG/basic/scenes/Main.json"
printf '%s\n' 'OutputCX=640' > "$CONFIG/basic/profiles/YouTube/basic.ini"

OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  bash "$RESTORE"

grep -q 'known-good' "$CONFIG/basic/scenes/Main.json"
grep -q 'OutputCX=1920' "$CONFIG/basic/profiles/YouTube/basic.ini"

# Restore must stop if OBS is running.
if PATH="$OBS_OPEN_BIN:$PATH" OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube bash "$RESTORE"; then
  echo "Restore unexpectedly ran while OBS was open" >&2
  exit 1
fi

# Unsafe scene/profile values must be rejected before cp is invoked.
NO_COPY_BIN="$TMP/no-copy-bin"
mkdir -p "$NO_COPY_BIN"
cat > "$NO_COPY_BIN/cp" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CP_LOG"
exit 0
SH
chmod +x "$NO_COPY_BIN/cp"

prepare_config_for_names() {
  local scene_file=$1
  local profile_name=$2
  local scene_path="$CONFIG/basic/scenes/$scene_file"
  local profile_path="$CONFIG/basic/profiles/$profile_name/basic.ini"

  mkdir -p "$(dirname "$scene_path")" "$(dirname "$profile_path")"
  printf '%s\n' '{"scene":"path-validation-fixture"}' > "$scene_path"
  printf '%s\n' 'OutputCX=1920' > "$profile_path"
  printf '%s\n' 'FirstRun=false' > "$CONFIG/global.ini"
}

assert_rejected_before_copy() {
  local script=$1
  local case_name=$2
  local scene_file=$3
  local profile_name=$4
  local copy_log="$TMP/$case_name.copy.log"
  local command_log="$TMP/$case_name.command.log"
  local status

  prepare_config_for_names "$scene_file" "$profile_name"
  rm -f "$copy_log"
  if CP_LOG="$copy_log" PATH="$NO_COPY_BIN:$PATH" \
    OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
    OBS_SCENE_FILE="$scene_file" OBS_PROFILE_NAME="$profile_name" \
    bash "$script" >"$command_log" 2>&1; then
    status=0
  else
    status=$?
  fi

  if [[ -s "$copy_log" ]]; then
    fail_regression "$case_name invoked cp before rejecting an unsafe path"
  elif [[ $status -eq 0 ]]; then
    fail_regression "$case_name accepted an unsafe path"
  fi
}

for script in "$SNAPSHOT" "$RESTORE"; do
  if [[ $script == "$SNAPSHOT" ]]; then
    operation=snapshot
  else
    operation=restore
  fi
  assert_rejected_before_copy "$script" "$operation-scene-traversal" '../escaped-scene.json' YouTube
  assert_rejected_before_copy "$script" "$operation-scene-slash" 'nested/Main.json' YouTube
  assert_rejected_before_copy "$script" "$operation-profile-traversal" Main.json '../EscapedProfile'
  assert_rejected_before_copy "$script" "$operation-profile-slash" Main.json 'nested/YouTube'
done

# A configured WirePlumber file is private snapshot state, never profile service data.
WIREPLUMBER_FILE="$TMP/config/wireplumber/wireplumber.conf.d/50-obs.conf"
mkdir -p "$(dirname "$WIREPLUMBER_FILE")"
printf '%s\n' 'monitor.alsa.rules = known-good' > "$WIREPLUMBER_FILE"

OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  OBS_WIREPLUMBER_FILE="$WIREPLUMBER_FILE" bash "$SNAPSHOT"

if [[ ! -f "$BACKUP/current/wireplumber.conf" ]]; then
  fail_regression 'snapshot did not capture OBS_WIREPLUMBER_FILE'
elif ! cmp "$WIREPLUMBER_FILE" "$BACKUP/current/wireplumber.conf"; then
  fail_regression 'snapshot WirePlumber copy differs from its configured source'
fi
if [[ -e "$BACKUP/current/service.json" ]]; then
  fail_regression 'snapshot exposed profile service.json'
fi

# Seed the expected private snapshot independently so restore is tested even when
# the snapshot implementation above is still missing.
printf '%s\n' 'monitor.alsa.rules = known-good' > "$BACKUP/current/wireplumber.conf"
printf '%s\n' 'monitor.alsa.rules = broken' > "$WIREPLUMBER_FILE"
OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  OBS_WIREPLUMBER_FILE="$WIREPLUMBER_FILE" bash "$RESTORE"
if ! cmp "$BACKUP/current/wireplumber.conf" "$WIREPLUMBER_FILE"; then
  fail_regression 'restore did not copy the configured WirePlumber file'
fi

# Restore must verify the optional copy, not merely invoke cp.
CORRUPT_CP_BIN="$TMP/corrupt-cp-bin"
mkdir -p "$CORRUPT_CP_BIN"
cat > "$CORRUPT_CP_BIN/cp" <<'SH'
#!/usr/bin/env bash
"$REAL_CP" "$@"
destination=${!#}
if [[ $destination == "$CORRUPT_TARGET" ]]; then
  printf '%s\n' 'monitor.alsa.rules = corrupted-after-copy' > "$destination"
fi
SH
chmod +x "$CORRUPT_CP_BIN/cp"
printf '%s\n' 'monitor.alsa.rules = broken-again' > "$WIREPLUMBER_FILE"
if REAL_CP=$(command -v cp) CORRUPT_TARGET="$WIREPLUMBER_FILE" \
  PATH="$CORRUPT_CP_BIN:$PATH" OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  OBS_WIREPLUMBER_FILE="$WIREPLUMBER_FILE" bash "$RESTORE" \
  >"$TMP/wireplumber-verification.log" 2>&1; then
  fail_regression 'restore did not detect a corrupted WirePlumber copy'
fi

# A private audio hook must be an owned, regular, non-symlink executable that is
# not writable by the group or other users.
HOOK_MARKER="$TMP/audio-hook-ran"
SAFE_HOOK="$TMP/safe-audio-hook"
cat > "$SAFE_HOOK" <<'SH'
#!/usr/bin/env bash
printf '%s\n' ran > "$HOOK_MARKER"
SH
chmod 700 "$SAFE_HOOK"
rm -f "$HOOK_MARKER"
HOOK_MARKER="$HOOK_MARKER" OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  OBS_AUDIO_RESTORE_SCRIPT="$SAFE_HOOK" bash "$RESTORE"
if [[ ! -f "$HOOK_MARKER" ]]; then
  fail_regression 'restore rejected or failed to run a safe private audio hook'
fi

assert_unsafe_hook_rejected() {
  local case_name=$1
  local hook=$2

  rm -f "$HOOK_MARKER"
  if HOOK_MARKER="$HOOK_MARKER" OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
    OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
    OBS_AUDIO_RESTORE_SCRIPT="$hook" bash "$RESTORE" \
    >"$TMP/$case_name.log" 2>&1; then
    fail_regression "restore accepted unsafe audio hook: $case_name"
  fi
}

SYMLINK_HOOK="$TMP/symlink-audio-hook"
ln -s "$SAFE_HOOK" "$SYMLINK_HOOK"
assert_unsafe_hook_rejected symlink "$SYMLINK_HOOK"

GROUP_WRITABLE_HOOK="$TMP/group-writable-audio-hook"
cp "$SAFE_HOOK" "$GROUP_WRITABLE_HOOK"
chmod 770 "$GROUP_WRITABLE_HOOK"
assert_unsafe_hook_rejected group-writable "$GROUP_WRITABLE_HOOK"

WORLD_WRITABLE_HOOK="$TMP/world-writable-audio-hook"
cp "$SAFE_HOOK" "$WORLD_WRITABLE_HOOK"
chmod 707 "$WORLD_WRITABLE_HOOK"
assert_unsafe_hook_rejected world-writable "$WORLD_WRITABLE_HOOK"

# fakeroot supplies fake ownership metadata while every fixture remains in TMP.
if ! command -v fakeroot >/dev/null 2>&1; then
  echo 'fakeroot is required to test foreign-owned audio hook rejection' >&2
  exit 1
fi
FOREIGN_HOOK="$TMP/foreign-owned-audio-hook"
cp "$SAFE_HOOK" "$FOREIGN_HOOK"
chmod 700 "$FOREIGN_HOOK"
rm -f "$HOOK_MARKER"
if HOOK_MARKER="$HOOK_MARKER" OBS_CONFIG_DIR="$CONFIG" OBS_BACKUP_DIR="$BACKUP" \
  OBS_SCENE_FILE=Main.json OBS_PROFILE_NAME=YouTube \
  OBS_AUDIO_RESTORE_SCRIPT="$FOREIGN_HOOK" RESTORE_SCRIPT="$RESTORE" \
  fakeroot -- bash -c 'chown 12345:12345 "$OBS_AUDIO_RESTORE_SCRIPT"; bash "$RESTORE_SCRIPT"' \
  >"$TMP/foreign-owned.log" 2>&1; then
  fail_regression 'restore accepted unsafe audio hook: foreign-owned'
fi

if [[ $FAILURES -ne 0 ]]; then
  printf '%s OBS regression test(s) failed\n' "$FAILURES" >&2
  exit 1
fi

echo "obs-back-to-default tests passed"
