#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
INSTALLER="$ROOT/scripts/install-skill.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

ALLOWED_SKILLS=(
  publish-html
  triple-review
  transcribe-parakeet
  obs-back-to-default
  reddit-verdict
)

for skill in "${ALLOWED_SKILLS[@]}"; do
  custom_skills="$TMP/custom-$skill"
  mkdir -p "$custom_skills"
  CLAUDE_SKILLS_DIR="$custom_skills" bash "$INSTALLER" "$skill"

  installed=("$custom_skills"/*)
  if [[ ${#installed[@]} -ne 1 || ${installed[0]} != "$custom_skills/$skill" ]]; then
    echo "Installer must install exactly the requested skill: $skill" >&2
    exit 1
  fi
  diff -r --exclude=__pycache__ "$ROOT/skills/$skill" "$custom_skills/$skill"
done

DEFAULT_HOME="$TMP/default-home"
HOME="$DEFAULT_HOME" env -u CLAUDE_SKILLS_DIR \
  bash "$INSTALLER" publish-html
test -f "$DEFAULT_HOME/.claude/skills/publish-html/SKILL.md"
test -f "$DEFAULT_HOME/.claude/skills/publish-html/publish.sh"

REJECTED_SKILLS="$TMP/rejected-skills"
mkdir -p "$REJECTED_SKILLS"
if CLAUDE_SKILLS_DIR="$REJECTED_SKILLS" bash "$INSTALLER" not-a-skill; then
  echo "Installer accepted an unknown skill" >&2
  exit 1
fi
if CLAUDE_SKILLS_DIR="$REJECTED_SKILLS" bash "$INSTALLER" ../publish-html; then
  echo "Installer accepted a traversal skill name" >&2
  exit 1
fi
if CLAUDE_SKILLS_DIR="$REJECTED_SKILLS" bash "$INSTALLER"; then
  echo "Installer accepted a missing skill name" >&2
  exit 1
fi
if CLAUDE_SKILLS_DIR="$REJECTED_SKILLS" \
  bash "$INSTALLER" publish-html triple-review; then
  echo "Installer accepted more than one skill name" >&2
  exit 1
fi

rejected_entries=("$REJECTED_SKILLS"/*)
if [[ -e ${rejected_entries[0]} ]]; then
  echo "Rejected installer input modified the destination" >&2
  exit 1
fi

echo "install-skill tests passed"
