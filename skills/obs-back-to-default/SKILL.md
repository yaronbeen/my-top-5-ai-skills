---
name: obs-back-to-default
description: Restore OBS Studio to a private known-good scene, profile, and global configuration. Use when OBS settings drift, audio breaks, or a repeatable recording setup needs to be recovered.
---

# OBS Back to Default

Restore a machine-specific OBS setup from a private known-good snapshot.

This skill captures and restores an explicit set of private OBS files rather than offering generic OBS advice.

## One-Time Setup

Choose the active scene file and profile directory:

```bash
export OBS_SCENE_FILE="Main.json"
export OBS_PROFILE_NAME="Recording"
```

Optional paths:

```bash
export OBS_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/obs-studio"
export OBS_BACKUP_DIR="$HOME/.local/share/obs-back-to-default"
```

`OBS_SCENE_FILE` and `OBS_PROFILE_NAME` must each be a basename, not a path. Values containing `/`, or values equal to `.` or `..`, are rejected before any files are copied.

To include one private WirePlumber configuration file in the snapshot, set its full path for both snapshot and restore:

```bash
export OBS_WIREPLUMBER_FILE="$HOME/.config/wireplumber/wireplumber.conf.d/50-recording.conf"
```

Close OBS and capture a working state:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/snapshot.sh"
```

The snapshot lives outside the skill directory by default. Keep it private. OBS scenes can include browser-source URLs, and profile files such as `service.json` may contain streaming credentials. The scripts never copy `service.json`.

## Restore Workflow

1. Check whether OBS is running with `pgrep -x obs`.
2. If it is running, ask the user to close it and verify again. OBS can overwrite restored files when it exits.
3. Verify the private snapshot exists.
4. Run:

```bash
bash "${CLAUDE_SKILL_DIR}/scripts/restore.sh"
```

5. If the machine has a separate, private hardware-audio recovery script, pass it explicitly:

```bash
export OBS_AUDIO_RESTORE_SCRIPT="$HOME/.local/bin/restore-recording-audio"
bash "${CLAUDE_SKILL_DIR}/scripts/restore.sh"
```

The audio script runs only after the restored files pass byte-for-byte verification. It must be a regular executable file, not a symlink, owned by the current user, and not writable by group or other users.

6. Open OBS and make a short test recording. Verify the expected microphone waveform, no duplicate capture, and clean playback.

## What the Public Script Restores

- One scene collection JSON file
- One profile's `basic.ini`
- OBS `global.ini`
- An optional WirePlumber file, restored to `OBS_WIREPLUMBER_FILE` and byte-verified
- An optional hardened audio recovery script, run after file verification

It does not restore stream keys, browser cookies, authentication files, or plugin caches.

## Adapt It to Your Machine

The real power is in adding your own verified checks. Useful examples include:

- Confirming ALSA microphone gain with `amixer`
- Ensuring one microphone is not captured by two OBS sources
- Restoring a PipeWire or WirePlumber override
- Confirming encoder, bitrate, frame rate, and recording container
- Verifying USB microphones are attached to the expected bus

Do not copy someone else's magic numbers. Record a known-good state for your own microphone, GPU, scene collection, and audio stack.
