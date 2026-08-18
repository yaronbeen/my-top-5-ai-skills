#!/usr/bin/env python3
"""Transcribe local audio or video with a Parakeet TDT model."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


DEFAULT_MODEL_DIR = (
    Path.home()
    / ".local/share/com.pais.handy/models/parakeet-tdt-0.6b-v3-int8"
)
SKILL_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_BINARY = SKILL_ROOT / "target/release/parakeet-transcribe"
LOCAL_PROTOCOL_WHITELIST = "file,pipe"


def run(command: list[str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, check=True, text=True, capture_output=True)


def make_private_directory(path: Path) -> None:
    missing: list[Path] = []
    current = path
    while not current.exists():
        missing.append(current)
        current = current.parent
    for directory in reversed(missing):
        directory.mkdir(mode=0o700)
        directory.chmod(0o700)
    path.chmod(0o700)


def write_private_text(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8")
    path.chmod(0o600)


def copy_private_file(source: Path, destination: Path) -> None:
    shutil.copyfile(source, destination)
    destination.chmod(0o600)


def ffprobe_duration(path: Path) -> float:
    result = run(
        [
            "ffprobe",
            "-v",
            "error",
            "-protocol_whitelist",
            LOCAL_PROTOCOL_WHITELIST,
            "-show_entries",
            "format=duration",
            "-of",
            "csv=p=0",
            str(path),
        ]
    )
    return float(result.stdout.strip())


def format_short_ts(seconds: float) -> str:
    total_seconds = max(0, int(seconds))
    hours, remainder = divmod(total_seconds, 3600)
    minutes, secs = divmod(remainder, 60)
    if hours:
        return f"{hours:02d}:{minutes:02d}:{secs:02d}"
    return f"{minutes:02d}:{secs:02d}"


def _timestamp_parts(seconds: float) -> tuple[int, int, int, int]:
    total_milliseconds = max(0, round(seconds * 1000))
    total_seconds, milliseconds = divmod(total_milliseconds, 1000)
    hours, remainder = divmod(total_seconds, 3600)
    minutes, secs = divmod(remainder, 60)
    return hours, minutes, secs, milliseconds


def format_srt_ts(seconds: float) -> str:
    hours, minutes, secs, milliseconds = _timestamp_parts(seconds)
    return f"{hours:02d}:{minutes:02d}:{secs:02d},{milliseconds:03d}"


def format_vtt_ts(seconds: float) -> str:
    hours, minutes, secs, milliseconds = _timestamp_parts(seconds)
    return f"{hours:02d}:{minutes:02d}:{secs:02d}.{milliseconds:03d}"


def parse_transcriber_output(
    text: str, offset_seconds: float
) -> tuple[str, list[tuple[float, float, str]]]:
    transcript, _, segment_blob = text.partition("\n---SEGMENTS---\n")
    segments: list[tuple[float, float, str]] = []
    for line in segment_blob.splitlines():
        parts = line.split("\t", 2)
        if len(parts) != 3:
            continue
        start_text, end_text, word = parts
        try:
            start = float(start_text) + offset_seconds
            end = float(end_text) + offset_seconds
        except ValueError:
            continue
        if word.strip():
            segments.append((start, end, word.strip()))
    return transcript.strip(), segments


def sentence_units(
    word_segments: list[tuple[float, float, str]],
) -> list[tuple[float, float, str]]:
    units: list[tuple[float, float, str]] = []
    words: list[str] = []
    start: float | None = None
    previous_end: float | None = None

    for segment_start, segment_end, word in word_segments:
        word = word.strip()
        if not word:
            continue
        if start is None:
            start = segment_start
        if previous_end is not None and segment_start - previous_end > 1.5 and words:
            units.append((start, previous_end, " ".join(words)))
            words = []
            start = segment_start
        words.append(word)
        previous_end = segment_end
        if word.endswith((".", "!", "?")):
            units.append((start, segment_end, " ".join(words)))
            words = []
            start = None
            previous_end = None

    if words and start is not None and previous_end is not None:
        units.append((start, previous_end, " ".join(words)))
    return units


def group_words_into_caption_lines(
    word_segments: list[tuple[float, float, str]],
    max_words_per_line: int = 6,
    max_line_duration: float = 4.0,
    silence_gap_threshold: float = 0.7,
) -> list[tuple[float, float, list[tuple[float, float, str]]]]:
    lines: list[tuple[float, float, list[tuple[float, float, str]]]] = []
    current: list[tuple[float, float, str]] = []

    def flush() -> None:
        if current:
            lines.append((current[0][0], current[-1][1], list(current)))
            current.clear()

    for word_start, word_end, word in word_segments:
        if not word.strip():
            continue
        should_break = bool(
            current
            and (
                len(current) >= max_words_per_line
                or word_end - current[0][0] > max_line_duration
                or word_start - current[-1][1] > silence_gap_threshold
                or current[-1][2].endswith((".", "!", "?"))
            )
        )
        if should_break:
            flush()
        current.append((word_start, word_end, word))
    flush()
    return lines


def generate_srt(
    word_segments: list[tuple[float, float, str]],
    max_words_per_line: int = 6,
    max_line_duration: float = 4.0,
) -> str:
    parts: list[str] = []
    lines = group_words_into_caption_lines(
        word_segments, max_words_per_line, max_line_duration
    )
    for index, (start, end, words) in enumerate(lines, 1):
        text = " ".join(word for _, _, word in words)
        parts.append(
            f"{index}\n{format_srt_ts(start)} --> {format_srt_ts(end)}\n{text}\n"
        )
    return "\n".join(parts)


def generate_vtt(
    word_segments: list[tuple[float, float, str]],
    max_words_per_line: int = 6,
    max_line_duration: float = 4.0,
) -> str:
    parts: list[str] = ["WEBVTT", ""]
    lines = group_words_into_caption_lines(
        word_segments, max_words_per_line, max_line_duration
    )
    for start, end, words in lines:
        text_parts = [words[0][2]]
        text_parts.extend(
            f"<{format_vtt_ts(word_start)}>{word}"
            for word_start, _, word in words[1:]
        )
        parts.append(
            f"{format_vtt_ts(start)} --> {format_vtt_ts(end)}\n"
            f"{' '.join(text_parts)}\n"
        )
    return "\n".join(parts)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Transcribe local audio or video with Parakeet"
    )
    parser.add_argument("input_path")
    parser.add_argument("--output-dir")
    parser.add_argument("--chunk-seconds", type=int, default=60)
    parser.add_argument(
        "--captions",
        choices=("srt", "vtt", "both", "none"),
        default="srt",
        help="caption output format (default: srt)",
    )
    parser.add_argument("--timestamps", choices=("both", "none"), default="both")
    parser.add_argument("--max-words-per-line", type=int, default=6)
    parser.add_argument("--max-line-duration", type=float, default=4.0)
    parser.add_argument(
        "--keep-chunks",
        action="store_true",
        help="retain the raw WAV chunks (disabled by default)",
    )
    parser.add_argument(
        "--model-dir",
        default=os.environ.get("PARAKEET_MODEL_DIR", str(DEFAULT_MODEL_DIR)),
    )
    parser.add_argument(
        "--binary",
        default=os.environ.get("PARAKEET_BINARY", str(DEFAULT_BINARY)),
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    input_path = Path(args.input_path).expanduser().resolve()
    model_dir = Path(args.model_dir).expanduser().resolve()
    binary = Path(args.binary).expanduser().resolve()

    if not input_path.is_file():
        print(f"Input file not found: {input_path}", file=sys.stderr)
        return 1
    if not model_dir.is_dir():
        print(f"Model directory not found: {model_dir}", file=sys.stderr)
        return 1
    if not binary.is_file():
        print(f"Parakeet binary not found: {binary}", file=sys.stderr)
        return 1
    if shutil.which("ffmpeg") is None or shutil.which("ffprobe") is None:
        print("ffmpeg and ffprobe are required", file=sys.stderr)
        return 1
    if args.chunk_seconds <= 0:
        print("--chunk-seconds must be greater than zero", file=sys.stderr)
        return 1

    output_dir = (
        Path(args.output_dir).expanduser().resolve()
        if args.output_dir
        else input_path.parent / "_transcripts" / input_path.stem
    )
    chunks_dir = output_dir / "chunks"
    make_private_directory(output_dir)
    make_private_directory(chunks_dir)
    if not args.keep_chunks:
        for stale_chunk in chunks_dir.glob("chunk-*.wav"):
            if stale_chunk.is_file() or stale_chunk.is_symlink():
                stale_chunk.unlink()
    duration = ffprobe_duration(input_path)

    full_text: list[str] = []
    all_words: list[tuple[float, float, str]] = []
    chunk_count = 0

    with tempfile.TemporaryDirectory(prefix="parakeet-") as temporary_name:
        temporary = Path(temporary_name)
        wav_path = temporary / "source.wav"
        run(
            [
                "ffmpeg",
                "-y",
                "-protocol_whitelist",
                LOCAL_PROTOCOL_WHITELIST,
                "-i",
                str(input_path),
                "-vn",
                "-ac",
                "1",
                "-ar",
                "16000",
                str(wav_path),
            ]
        )
        chunk_pattern = temporary / "chunk-%03d.wav"
        run(
            [
                "ffmpeg",
                "-y",
                "-protocol_whitelist",
                LOCAL_PROTOCOL_WHITELIST,
                "-i",
                str(wav_path),
                "-f",
                "segment",
                "-segment_time",
                str(args.chunk_seconds),
                "-c",
                "copy",
                str(chunk_pattern),
            ]
        )
        chunk_files = sorted(temporary.glob("chunk-*.wav"))
        chunk_count = len(chunk_files)
        offset = 0.0
        for chunk_file in chunk_files:
            chunk_duration = ffprobe_duration(chunk_file)
            result = run(
                [
                    str(binary),
                    "--granularity",
                    "word",
                    str(model_dir),
                    str(chunk_file),
                ]
            )
            transcript, words = parse_transcriber_output(result.stdout, offset)
            if transcript:
                full_text.append(f"[{format_short_ts(offset)}] {transcript}")
            all_words.extend(words)
            if args.keep_chunks:
                copy_private_file(chunk_file, chunks_dir / chunk_file.name)
            write_private_text(
                chunks_dir / f"{chunk_file.stem}.txt", result.stdout
            )
            offset += chunk_duration

    transcript_path = output_dir / "transcript.txt"
    write_private_text(transcript_path, "\n\n".join(full_text))

    words_path = output_dir / "words.tsv"
    write_private_text(
        words_path,
        "\n".join(f"{start:.3f}\t{end:.3f}\t{word}" for start, end, word in all_words),
    )

    timestamped_path = output_dir / "transcript-timestamped.txt"
    if args.timestamps == "both":
        write_private_text(
            timestamped_path,
            "\n".join(
                f"{format_short_ts(start)} - {text}"
                for start, _, text in sentence_units(all_words)
            ),
        )
    elif timestamped_path.exists() or timestamped_path.is_symlink():
        timestamped_path.unlink()

    caption_paths: list[Path] = []
    srt_path = output_dir / "captions.srt"
    vtt_path = output_dir / "captions.vtt"
    if args.captions in ("srt", "both"):
        write_private_text(
            srt_path,
            generate_srt(all_words, args.max_words_per_line, args.max_line_duration),
        )
        caption_paths.append(srt_path)
    elif srt_path.exists() or srt_path.is_symlink():
        srt_path.unlink()
    if args.captions in ("vtt", "both"):
        write_private_text(
            vtt_path,
            generate_vtt(all_words, args.max_words_per_line, args.max_line_duration),
        )
        caption_paths.append(vtt_path)
    elif vtt_path.exists() or vtt_path.is_symlink():
        vtt_path.unlink()

    summary_path = output_dir / "summary.txt"
    write_private_text(
        summary_path,
        "\n".join(
            [
                f"input={input_path}",
                f"duration_seconds={duration:.3f}",
                f"chunk_seconds={args.chunk_seconds}",
                f"chunk_count={chunk_count}",
                f"transcript={transcript_path}",
                f"words={words_path}",
                f"timestamped={timestamped_path if timestamped_path.exists() else 'disabled'}",
                f"captions={','.join(map(str, caption_paths)) if caption_paths else 'disabled'}",
                f"raw_chunks={'retained' if args.keep_chunks else 'disabled'}",
            ]
        ),
    )

    print(f"Transcript: {transcript_path}")
    if timestamped_path.exists():
        print(f"Timestamped: {timestamped_path}")
    for caption_path in caption_paths:
        print(f"Captions: {caption_path}")
    print(f"Duration: {duration:.1f}s")
    print(f"Chunks: {chunk_count}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
