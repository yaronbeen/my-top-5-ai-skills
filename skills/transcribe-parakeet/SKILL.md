---
name: transcribe-parakeet
description: Transcribe local audio or video with a local Parakeet model, producing text, timestamps, and SRT or VTT captions. Use when fast private transcription should run without a hosted speech API.
---

# Transcribe Parakeet

Use a local Parakeet TDT model and binary to turn audio or video into a transcript and caption files.

## Prerequisites

- `ffmpeg` and `ffprobe`
- A local Parakeet model directory
- Rust and Cargo to build the vendored `parakeet-transcribe` source, or a compatible prebuilt binary that supports `--granularity word`

The helper checks the standard Handy model location and the binary built inside the installed skill by default:

```text
~/.local/share/com.pais.handy/models/parakeet-tdt-0.6b-v3-int8
<installed-skill>/target/release/parakeet-transcribe
```

Override them with `PARAKEET_MODEL_DIR`, `PARAKEET_BINARY`, `--model-dir`, or `--binary`.

Build the vendored binary before the first run:

```bash
cargo build --release --manifest-path "${CLAUDE_SKILL_DIR}/Cargo.toml"
```

## Workflow

1. Inspect the input duration with `ffprobe`.
2. Run the helper:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/transcribe_parakeet.py" "/absolute/path/video.mp4"
```

3. The default caption output is SRT only. For both caption formats:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/transcribe_parakeet.py" "/absolute/path/video.mp4" --captions both
```

4. For a custom model or binary:

```bash
python3 "${CLAUDE_SKILL_DIR}/scripts/transcribe_parakeet.py" input.wav \
  --model-dir "/path/to/model" \
  --binary "/path/to/parakeet-transcribe"
```

5. Return the generated paths, duration, and chunk count. Show only a short sample unless the user asks for the full transcript.

## Pipeline

The helper converts the input to 16 kHz mono WAV, splits long media into chunks, runs local inference with word granularity, offsets timestamps back onto the original timeline, and writes:

```text
_transcripts/<input-stem>/
  transcript.txt
  transcript-timestamped.txt
  words.tsv
  captions.srt
  captions.vtt
  summary.txt
  chunks/
    chunk-000.txt
```

Chunking is important. Sending an entire long recording through one inference call can produce model or ONNX shape errors. The default is 60 seconds per chunk.
Raw `chunk-*.wav` files are deleted by default; pass `--keep-chunks` to copy them into `chunks/`. Per-chunk inference text remains available for diagnostics.

## Useful Options

- `--chunk-seconds 45`
- `--captions srt|vtt|both|none`
- `--timestamps both|none`
- `--max-words-per-line 6`
- `--max-line-duration 4.0`
- `--output-dir /custom/path`
- `--keep-chunks`
