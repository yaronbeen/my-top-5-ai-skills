#!/usr/bin/env bash
set -euo pipefail

if pgrep -x obs >/dev/null 2>&1; then
  echo "Error: close OBS before taking a snapshot" >&2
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

SCENE_SOURCE="$OBS_CONFIG_DIR/basic/scenes/$OBS_SCENE_FILE"
PROFILE_SOURCE="$OBS_CONFIG_DIR/basic/profiles/$OBS_PROFILE_NAME/basic.ini"
GLOBAL_SOURCE="$OBS_CONFIG_DIR/global.ini"

for source in "$SCENE_SOURCE" "$PROFILE_SOURCE" "$GLOBAL_SOURCE"; do
  if [[ ! -f "$source" ]]; then
    echo "Error: required OBS file not found: $source" >&2
    exit 1
  fi
done

if [[ -n ${OBS_WIREPLUMBER_FILE:-} && ! -f "$OBS_WIREPLUMBER_FILE" ]]; then
  echo "Error: configured WirePlumber file not found: $OBS_WIREPLUMBER_FILE" >&2
  exit 1
fi

umask 077
mkdir -p "$OBS_BACKUP_DIR/current"
chmod 700 "$OBS_BACKUP_DIR" "$OBS_BACKUP_DIR/current"
cp "$SCENE_SOURCE" "$OBS_BACKUP_DIR/current/scene.json"
cp "$PROFILE_SOURCE" "$OBS_BACKUP_DIR/current/profile.ini"
cp "$GLOBAL_SOURCE" "$OBS_BACKUP_DIR/current/global.ini"
if [[ -n ${OBS_WIREPLUMBER_FILE:-} ]]; then
  cp "$OBS_WIREPLUMBER_FILE" "$OBS_BACKUP_DIR/current/wireplumber.conf"
else
  rm -f "$OBS_BACKUP_DIR/current/wireplumber.conf"
fi
rm -f "$OBS_BACKUP_DIR/current/service.json"
chmod 600 "$OBS_BACKUP_DIR/current/scene.json" \
  "$OBS_BACKUP_DIR/current/profile.ini" \
  "$OBS_BACKUP_DIR/current/global.ini"
if [[ -n ${OBS_WIREPLUMBER_FILE:-} ]]; then
  chmod 600 "$OBS_BACKUP_DIR/current/wireplumber.conf"
fi

echo "Known-good OBS snapshot saved to: $OBS_BACKUP_DIR/current"
echo "Keep this directory private; scene files may contain private URLs."
