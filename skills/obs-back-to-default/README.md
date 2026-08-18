# OBS Back to Default

Restore OBS Studio to a private known-good state when settings drift or audio breaks. This is the reusable frame; the real known-good values stay on your machine, not in this repository.

## What it does

It captures and restores an explicit set of OBS files rather than offering generic advice:

- One scene collection JSON file
- One profile's `basic.ini`
- OBS `global.ini`
- An optional WirePlumber file, byte-verified on restore
- An optional private audio recovery script, run only after the files verify

It intentionally skips `service.json`, which can hold streaming credentials.

## When Claude uses it

When you say things like "restore OBS", "OBS back to default", or "fix my OBS audio".

## Install

```bash
bash scripts/install-skill.sh obs-back-to-default
```

## Configure

```bash
export OBS_SCENE_FILE="Main.json"       # basename only, no slashes
export OBS_PROFILE_NAME="Recording"     # basename only, no slashes
```

Optional overrides:

```bash
export OBS_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/obs-studio"
export OBS_BACKUP_DIR="$HOME/.local/share/obs-back-to-default"
export OBS_WIREPLUMBER_FILE="$HOME/.config/wireplumber/wireplumber.conf.d/50-recording.conf"
export OBS_AUDIO_RESTORE_SCRIPT="$HOME/.local/bin/restore-recording-audio"
```

## Workflow

1. Close OBS. It can overwrite restored files when it exits.
2. Capture a working state once:

   ```bash
   bash skills/obs-back-to-default/scripts/snapshot.sh
   ```

3. Restore it later when things drift:

   ```bash
   bash skills/obs-back-to-default/scripts/restore.sh
   ```

4. Open OBS and make a short test recording.

## Safety

- `OBS_SCENE_FILE` and `OBS_PROFILE_NAME` must be basenames. Values with `/`, `.`, or `..` are rejected before any copy, so they cannot be used to escape the OBS directories.
- The snapshot lives outside this repository and is git-ignored. Scene collections can contain private browser-source URLs.
- The optional audio hook runs only if it is a regular non-symlink executable owned by the current user and not writable by group or others.

## Public vs private

The repository ships the snapshot-and-restore frame, not a real machine snapshot. Record a known-good state for your own microphone, GPU, scene collection, and audio stack. Do not copy anyone else's device serials or magic numbers.

## See also

- [`SKILL.md`](SKILL.md) for the full restore procedure and adaptation checklist
- [`scripts/snapshot.sh`](scripts/snapshot.sh) and [`scripts/restore.sh`](scripts/restore.sh)
