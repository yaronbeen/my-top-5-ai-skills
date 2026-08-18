from __future__ import annotations

import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "skills/transcribe-parakeet/scripts/transcribe_parakeet.py"
SPEC = importlib.util.spec_from_file_location("transcribe_parakeet", MODULE_PATH)
assert SPEC and SPEC.loader
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)

SKILL_ROOT = ROOT / "skills/transcribe-parakeet"
NETWORK_PROTOCOLS = {
    "ftp",
    "http",
    "https",
    "rtmp",
    "rtsp",
    "sftp",
    "smb",
    "tcp",
    "tls",
    "udp",
}


class FakePipeline:
    chunk_durations = (1.25, 1.75, 1.50)

    def __init__(self, root: Path) -> None:
        self.input_path = root / "recording.mp4"
        self.input_path.write_bytes(b"not real media")
        self.model_dir = root / "model"
        self.model_dir.mkdir()
        self.binary = root / "parakeet-transcribe"
        self.binary.write_text("fake", encoding="utf-8")
        self.output_dir = root / "output"
        self.commands: list[list[str]] = []

    def fake_run(self, command: list[str]) -> subprocess.CompletedProcess[str]:
        self.commands.append(list(command))
        executable = Path(command[0]).name

        if executable == "ffprobe":
            target = Path(command[-1])
            if target.stem.startswith("chunk-"):
                index = int(target.stem.removeprefix("chunk-"))
                duration = self.chunk_durations[index]
            else:
                duration = sum(self.chunk_durations)
            return subprocess.CompletedProcess(command, 0, stdout=f"{duration}\n", stderr="")

        if executable == "ffmpeg":
            output = Path(command[-1])
            if "%03d" in output.name:
                for index in range(len(self.chunk_durations)):
                    chunk = output.with_name(output.name.replace("%03d", f"{index:03d}"))
                    chunk.write_bytes(f"chunk {index}".encode())
            else:
                output.write_bytes(b"source wav")
            return subprocess.CompletedProcess(command, 0, stdout="", stderr="")

        if Path(command[0]) == self.binary:
            chunk = Path(command[-1])
            index = int(chunk.stem.removeprefix("chunk-"))
            stdout = (
                f"chunk {index}\n---SEGMENTS---\n"
                f"0.100\t0.200\tword{index}\n"
            )
            return subprocess.CompletedProcess(command, 0, stdout=stdout, stderr="")

        raise AssertionError(f"Unexpected command: {command}")

    def invoke(self, *extra_args: str) -> int:
        argv = [
            str(self.input_path),
            "--output-dir",
            str(self.output_dir),
            "--chunk-seconds",
            "2",
            "--model-dir",
            str(self.model_dir),
            "--binary",
            str(self.binary),
            *extra_args,
        ]
        with (
            patch.object(MODULE, "run", side_effect=self.fake_run),
            patch.object(MODULE.shutil, "which", side_effect=lambda name: f"/fake/{name}"),
        ):
            return MODULE.main(argv)


def assert_local_only_protocols(
    test: unittest.TestCase, command: list[str]
) -> None:
    test.assertIn("-protocol_whitelist", command, command)
    whitelist_index = command.index("-protocol_whitelist")
    test.assertLess(whitelist_index + 1, len(command), command)
    allowed = set(command[whitelist_index + 1].split(","))
    test.assertIn("file", allowed, command)
    test.assertTrue(NETWORK_PROTOCOLS.isdisjoint(allowed), command)


class TimestampTests(unittest.TestCase):
    def test_srt_rounding_carries_into_next_minute(self) -> None:
        self.assertEqual(MODULE.format_srt_ts(59.9996), "00:01:00,000")

    def test_vtt_rounding_carries_into_next_hour(self) -> None:
        self.assertEqual(MODULE.format_vtt_ts(3599.9996), "01:00:00.000")


class GroupingTests(unittest.TestCase):
    def test_sentence_units_split_on_punctuation_and_silence(self) -> None:
        words = [
            (0.00, 0.20, "First"),
            (0.21, 0.50, "sentence."),
            (2.20, 2.40, "After"),
            (2.41, 2.70, "silence"),
        ]
        self.assertEqual(
            MODULE.sentence_units(words),
            [(0.0, 0.5, "First sentence."), (2.2, 2.7, "After silence")],
        )

    def test_caption_lines_respect_word_limit(self) -> None:
        words = [(index * 0.2, index * 0.2 + 0.1, str(index)) for index in range(5)]
        lines = MODULE.group_words_into_caption_lines(words, max_words_per_line=2)
        self.assertEqual([len(line[2]) for line in lines], [2, 2, 1])

    def test_empty_segments_produce_valid_empty_vtt(self) -> None:
        self.assertEqual(MODULE.generate_vtt([]), "WEBVTT\n")


class PipelineContractTests(unittest.TestCase):
    def test_chunk_offsets_use_cumulative_actual_durations(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))

            self.assertEqual(pipeline.invoke(), 0)

            words = (pipeline.output_dir / "words.tsv").read_text(
                encoding="utf-8"
            )
            starts = [float(line.split("\t", 1)[0]) for line in words.splitlines()]
            self.assertEqual(starts, [0.100, 1.350, 3.100])

    def test_ffprobe_duration_uses_local_only_protocol_whitelist(self) -> None:
        command: list[str] = []

        def fake_run(received: list[str]) -> subprocess.CompletedProcess[str]:
            command.extend(received)
            return subprocess.CompletedProcess(received, 0, stdout="1.0\n", stderr="")

        with patch.object(MODULE, "run", side_effect=fake_run):
            self.assertEqual(MODULE.ffprobe_duration(Path("local.wav")), 1.0)

        assert_local_only_protocols(self, command)

    def test_every_ffmpeg_and_ffprobe_command_is_local_only(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))

            self.assertEqual(pipeline.invoke(), 0)

            media_commands = [
                command
                for command in pipeline.commands
                if Path(command[0]).name in {"ffmpeg", "ffprobe"}
            ]
            self.assertGreaterEqual(len(media_commands), 3)
            for command in media_commands:
                assert_local_only_protocols(self, command)

    def test_outputs_are_private_even_with_permissive_umask(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))
            previous_umask = os.umask(0)
            try:
                self.assertEqual(pipeline.invoke(), 0)
            finally:
                os.umask(previous_umask)

            paths = [pipeline.output_dir, *pipeline.output_dir.rglob("*")]
            self.assertGreater(len(paths), 1)
            for path in paths:
                expected = 0o700 if path.is_dir() else 0o600
                actual = path.stat().st_mode & 0o777
                self.assertEqual(actual, expected, f"unexpected mode for {path}")

    def test_captions_none_removes_stale_srt_and_vtt(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))

            self.assertEqual(pipeline.invoke("--captions", "both"), 0)
            srt_path = pipeline.output_dir / "captions.srt"
            vtt_path = pipeline.output_dir / "captions.vtt"
            self.assertTrue(srt_path.is_file())
            self.assertTrue(vtt_path.is_file())

            self.assertEqual(pipeline.invoke("--captions", "none"), 0)
            self.assertFalse(srt_path.exists())
            self.assertFalse(vtt_path.exists())

    def test_srt_only_default_is_visible_and_matches_output(self) -> None:
        parser = MODULE.build_parser()
        self.assertEqual(parser.get_default("captions"), "srt")
        self.assertIn("default: srt", parser.format_help().lower())

        skill_text = (SKILL_ROOT / "SKILL.md").read_text(encoding="utf-8")
        default_caption_lines = [
            line.lower()
            for line in skill_text.splitlines()
            if "default" in line.lower() and "caption" in line.lower()
        ]
        self.assertTrue(
            any("srt" in line and "vtt" not in line for line in default_caption_lines),
            "SKILL.md must identify SRT as the only default caption format",
        )

        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))
            self.assertEqual(pipeline.invoke(), 0)
            self.assertTrue((pipeline.output_dir / "captions.srt").is_file())
            self.assertFalse((pipeline.output_dir / "captions.vtt").exists())

    def test_default_run_does_not_retain_raw_wav_chunks(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))

            self.assertEqual(pipeline.invoke(), 0)

            retained = sorted(pipeline.output_dir.rglob("chunk-*.wav"))
            self.assertEqual(retained, [])

    def test_keep_chunks_option_explicitly_retains_raw_wav_chunks(self) -> None:
        parser = MODULE.build_parser()
        keep_chunks_action = next(
            (
                action
                for action in parser._actions
                if "--keep-chunks" in action.option_strings
            ),
            None,
        )
        self.assertIsNotNone(keep_chunks_action)
        self.assertFalse(parser.parse_args(["input.wav"]).keep_chunks)
        self.assertTrue(parser.parse_args(["input.wav", "--keep-chunks"]).keep_chunks)

        with tempfile.TemporaryDirectory() as temporary_name:
            pipeline = FakePipeline(Path(temporary_name))
            self.assertEqual(pipeline.invoke("--keep-chunks"), 0)
            retained = sorted(pipeline.output_dir.rglob("chunk-*.wav"))
            self.assertEqual(
                [path.name for path in retained],
                ["chunk-000.wav", "chunk-001.wav", "chunk-002.wav"],
            )


class NativeSourceTests(unittest.TestCase):
    def test_bespoke_binary_has_buildable_cargo_source_tree(self) -> None:
        manifest = SKILL_ROOT / "Cargo.toml"
        main_source = SKILL_ROOT / "src/main.rs"
        self.assertTrue(manifest.is_file(), str(manifest))
        self.assertTrue(main_source.is_file(), str(main_source))

        cargo = shutil.which("cargo")
        if cargo is None:
            return

        with tempfile.TemporaryDirectory() as temporary_name:
            crate = Path(temporary_name) / "transcribe-parakeet"
            shutil.copytree(SKILL_ROOT, crate)
            result = subprocess.run(
                [cargo, "check", "--quiet"],
                cwd=crate,
                text=True,
                capture_output=True,
                timeout=120,
                check=False,
            )
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
