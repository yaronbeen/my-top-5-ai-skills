#!/usr/bin/env bash
set -euo pipefail

if pgrep -x obs >/dev/null 2>&1; then
  echo "Error: close OBS before restoring its configuration" >&2
  exit 1
fi

: "${OBS_SCENE_FILE:?Set OBS_SCENE_FILE, for example Main.json}"
: "${OBS_PROFILE_NAME:?Set OBS_PROFILE_NAME, for example Recording}"

for name in "$OBS_SCENE_FILE" "$OBS_PROFILE_NAME"; do
  if [[ $name == */* || $name == . || $name == .. ]]; then
    echo "Error: scene and profile names must be safe basenames" >&2
    exit 1
  fi
done

OBS_CONFIG_DIR=${OBS_CONFIG_DIR:-"${XDG_CONFIG_HOME:-$HOME/.config}/obs-studio"}
OBS_BACKUP_DIR=${OBS_BACKUP_DIR:-"$HOME/.local/share/obs-back-to-default"}
SNAPSHOT_DIR="$OBS_BACKUP_DIR/current"

for source in scene.json profile.ini global.ini; do
  if [[ ! -f "$SNAPSHOT_DIR/$source" ]]; then
    echo "Error: snapshot file not found: $SNAPSHOT_DIR/$source" >&2
    exit 1
  fi
done

if [[ -n ${OBS_WIREPLUMBER_FILE:-} && ! -f "$SNAPSHOT_DIR/wireplumber.conf" ]]; then
  echo "Error: snapshot file not found: $SNAPSHOT_DIR/wireplumber.conf" >&2
  exit 1
fi

if [[ -n ${OBS_AUDIO_RESTORE_SCRIPT:-} ]]; then
  if [[ -L "$OBS_AUDIO_RESTORE_SCRIPT" || ! -f "$OBS_AUDIO_RESTORE_SCRIPT" || ! -x "$OBS_AUDIO_RESTORE_SCRIPT" ]]; then
    echo "Error: OBS_AUDIO_RESTORE_SCRIPT must be a regular, non-symlink executable" >&2
    exit 1
  fi
  if [[ $(stat -c %u -- "$OBS_AUDIO_RESTORE_SCRIPT") != $(id -u) ]]; then
    echo "Error: OBS_AUDIO_RESTORE_SCRIPT must be owned by the current user" >&2
    exit 1
  fi
  AUDIO_SCRIPT_MODE=$(stat -c %a -- "$OBS_AUDIO_RESTORE_SCRIPT")
  if (( (8#$AUDIO_SCRIPT_MODE & 022) != 0 )); then
    echo "Error: OBS_AUDIO_RESTORE_SCRIPT must not be group- or world-writable" >&2
    exit 1
  fi
fi

SCENE_TARGET="$OBS_CONFIG_DIR/basic/scenes/$OBS_SCENE_FILE"
PROFILE_TARGET="$OBS_CONFIG_DIR/basic/profiles/$OBS_PROFILE_NAME/basic.ini"
GLOBAL_TARGET="$OBS_CONFIG_DIR/global.ini"

mkdir -p "$(dirname "$SCENE_TARGET")" "$(dirname "$PROFILE_TARGET")"
if [[ -n ${OBS_WIREPLUMBER_FILE:-} ]]; then
  mkdir -p "$(dirname "$OBS_WIREPLUMBER_FILE")"
fi
cp "$SNAPSHOT_DIR/scene.json" "$SCENE_TARGET"
cp "$SNAPSHOT_DIR/profile.ini" "$PROFILE_TARGET"
cp "$SNAPSHOT_DIR/global.ini" "$GLOBAL_TARGET"
if [[ -n ${OBS_WIREPLUMBER_FILE:-} ]]; then
  cp "$SNAPSHOT_DIR/wireplumber.conf" "$OBS_WIREPLUMBER_FILE"
fi

cmp "$SNAPSHOT_DIR/scene.json" "$SCENE_TARGET"
cmp "$SNAPSHOT_DIR/profile.ini" "$PROFILE_TARGET"
cmp "$SNAPSHOT_DIR/global.ini" "$GLOBAL_TARGET"
if [[ -n ${OBS_WIREPLUMBER_FILE:-} ]]; then
  cmp "$SNAPSHOT_DIR/wireplumber.conf" "$OBS_WIREPLUMBER_FILE"
fi

if [[ -n "${OBS_AUDIO_RESTORE_SCRIPT:-}" ]]; then
  "$OBS_AUDIO_RESTORE_SCRIPT"
fi

echo "OBS known-good configuration restored. Open OBS and make a test recording."
