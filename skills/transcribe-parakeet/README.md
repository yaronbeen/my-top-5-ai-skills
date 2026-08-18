# Transcribe Parakeet

Turn a local audio or video file into a transcript, word-level timestamps, and SRT or VTT captions, without sending the recording to a hosted speech API.

## What it does

FFmpeg converts the input into 16 kHz mono WAV. The helper splits long audio into bounded chunks so inference stays stable, runs a local Parakeet TDT model on each chunk with word granularity, and stitches the word timings back onto one continuous timeline using each chunk's measured duration.

## When Claude uses it

When you point it at a local media file and want text output: a transcript, timestamps, or captions.

## Prerequisites

- `ffmpeg` and `ffprobe`
- Rust and Cargo to build the small vendored binary, or a compatible prebuilt one
- A local Parakeet TDT model directory

## Install and build

```bash
bash scripts/install-skill.sh transcribe-parakeet
cargo build --release --manifest-path skills/transcribe-parakeet/Cargo.toml
```

The Rust source is vendored in [`src/main.rs`](src/main.rs), with `transcribe-rs` pinned in [`Cargo.toml`](Cargo.toml) and the full dependency graph locked in [`Cargo.lock`](Cargo.lock), so the build resolves the same versions that produced the tested binary rather than assuming one exists in a private cache.

## Use

```bash
python3 skills/transcribe-parakeet/scripts/transcribe_parakeet.py recording.mkv --captions both
```

Point at a custom model or binary when the defaults do not apply:

```bash
python3 skills/transcribe-parakeet/scripts/transcribe_parakeet.py input.wav \
  --model-dir /path/to/model \
  --binary /path/to/parakeet-transcribe
```

You can also set `PARAKEET_MODEL_DIR` and `PARAKEET_BINARY` instead of passing flags.

## Options

| Flag | Default | Meaning |
|---|---|---|
| `--captions` | `srt` | `srt`, `vtt`, `both`, or `none` |
| `--timestamps` | `both` | `both` or `none` |
| `--chunk-seconds` | `60` | Seconds of audio per inference chunk |
| `--max-words-per-line` | `6` | Caption line length |
| `--max-line-duration` | `4.0` | Caption line duration in seconds |
| `--keep-chunks` | off | Retain the raw WAV chunks |
| `--output-dir` | `_transcripts/<stem>/` | Where to write outputs |

## Output

```text
_transcripts/<input-stem>/
  transcript.txt
  transcript-timestamped.txt
  words.tsv
  captions.srt
  captions.vtt          # only with --captions vtt or both
  summary.txt           # run metadata, not an AI summary of the audio
  chunks/               # per-chunk inference text
```

## Privacy

FFmpeg inputs are restricted to local protocols, output directories are created `0700` and files `0600` regardless of your umask, generated media is ignored by Git, stale caption files are removed on reruns, and raw WAV chunks are kept only with `--keep-chunks`. Running locally avoids a hosted API, but it does not guarantee accuracy: check names, numbers, and captions before publishing.

## See also

- [`SKILL.md`](SKILL.md) for the agent workflow and full pipeline notes
