from __future__ import annotations

import hashlib
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
EXPECTED_SKILLS = {
    "publish-html",
    "triple-review",
    "transcribe-parakeet",
    "obs-back-to-default",
    "reddit-verdict",
}


class RepositoryTests(unittest.TestCase):
    def test_all_five_skills_have_valid_frontmatter(self) -> None:
        skills_dir = ROOT / "skills"
        names = {path.name for path in skills_dir.iterdir() if path.is_dir()}
        self.assertEqual(names, EXPECTED_SKILLS)

        for name in EXPECTED_SKILLS:
            content = (skills_dir / name / "SKILL.md").read_text(encoding="utf-8")
            self.assertTrue(content.startswith("---\n"), name)
            self.assertRegex(content, rf"(?m)^name: {re.escape(name)}$")
            self.assertRegex(content, r"(?m)^description: .+")

    def test_public_files_contain_no_user_specific_home_paths(self) -> None:
        personal_home = re.compile(r"/(?:home|Users)/[A-Za-z0-9._-]+/")
        for path in ROOT.rglob("*"):
            if not path.is_file() or ".git" in path.parts or path.suffix == ".pyc":
                continue
            content = path.read_text(encoding="utf-8", errors="ignore")
            self.assertIsNone(personal_home.search(content), str(path))

    def test_optional_private_denylist_is_supplied_outside_test_source(self) -> None:
        forbidden = tuple(
            value.strip()
            for value in os.environ.get("PUBLIC_REPOSITORY_PRIVATE_DENYLIST", "").splitlines()
            if value.strip()
        )
        for path in ROOT.rglob("*"):
            if not path.is_file() or ".git" in path.parts or path.suffix == ".pyc":
                continue
            content = path.read_text(encoding="utf-8", errors="ignore")
            for value in forbidden:
                self.assertNotIn(value, content, f"private denylist match in {path}")

    def test_no_secret_shaped_assignments(self) -> None:
        secret_pattern = re.compile(
            r"(?i)(api[_-]?key|token|password|secret)\s*=\s*['\"][^'{\"$][^'\"]{7,}['\"]"
        )
        for path in ROOT.rglob("*"):
            if not path.is_file() or ".git" in path.parts or path.suffix == ".pyc":
                continue
            content = path.read_text(encoding="utf-8", errors="ignore")
            self.assertIsNone(secret_pattern.search(content), str(path))

    def test_generated_transcript_media_and_caption_artifacts_are_ignored(self) -> None:
        generated_artifacts = (
            "_transcripts/demo/transcript.txt",
            "_transcripts/demo/transcript-timestamped.txt",
            "_transcripts/demo/words.tsv",
            "_transcripts/demo/summary.txt",
            "_transcripts/demo/chunks/chunk-000.wav",
            "recording.wav",
            "recording.mp3",
            "recording.mp4",
            "recording.mkv",
            "captions.srt",
            "captions.vtt",
        )
        with tempfile.TemporaryDirectory() as temporary_name:
            temporary = Path(temporary_name)
            (temporary / ".gitignore").write_text(
                (ROOT / ".gitignore").read_text(encoding="utf-8"),
                encoding="utf-8",
            )
            subprocess.run(
                ["git", "init", "--quiet", str(temporary)],
                check=True,
                capture_output=True,
                text=True,
            )
            for artifact in generated_artifacts:
                with self.subTest(artifact=artifact):
                    result = subprocess.run(
                        ["git", "-C", str(temporary), "check-ignore", "--quiet", artifact],
                        check=False,
                    )
                    self.assertEqual(result.returncode, 0, f"not ignored: {artifact}")

    def test_readme_documents_claude_code_personal_skills(self) -> None:
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        expectations = {
            "runtime": r"(?i)Claude Code",
            "personal skill location": r"(?:~|\$HOME)/\.claude/skills",
            "invocation example": r"(?m)(?:^|\s)/publish-html(?:\s|`|$)",
        }
        for contract, pattern in expectations.items():
            with self.subTest(contract=contract):
                self.assertRegex(readme, pattern)

    def test_bundled_script_paths_are_independent_of_working_directory(self) -> None:
        scripted_skills = (
            "publish-html",
            "transcribe-parakeet",
            "obs-back-to-default",
        )
        for name in scripted_skills:
            content = (ROOT / "skills" / name / "SKILL.md").read_text(
                encoding="utf-8"
            )
            with self.subTest(skill=name):
                self.assertIn("${CLAUDE_SKILL_DIR}", content)
                self.assertNotRegex(content, r"(?m)(?:bash|python3) scripts/")

    def test_article_commands_reference_existing_repository_files(self) -> None:
        article = (ROOT / "article/substack-draft.md").read_text(encoding="utf-8")
        bash_blocks = re.findall(r"```bash\s*\n(.*?)```", article, flags=re.DOTALL)
        command_paths = []
        for block in bash_blocks:
            command_paths.extend(
                re.findall(
                    r"\b(?:bash|python3)\s+[\"']?([^\"'\s\\]+)",
                    block.replace("\\\n", " "),
                )
            )
        self.assertGreater(len(command_paths), 0, "no repository commands found")
        for command_path in command_paths:
            with self.subTest(command_path=command_path):
                self.assertTrue(
                    (ROOT / command_path).is_file(),
                    f"article command path does not exist: {command_path}",
                )

    def test_reddit_verdict_matches_upstream_archive(self) -> None:
        skill = ROOT / "skills/reddit-verdict/SKILL.md"
        digest = hashlib.sha256(skill.read_bytes()).hexdigest()
        self.assertEqual(
            digest,
            "c0a97bab2e54899ea83c681d95351461794396cb090cc49f0c27e250bf4c9023",
        )


if __name__ == "__main__":
    unittest.main()
