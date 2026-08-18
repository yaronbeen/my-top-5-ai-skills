#!/usr/bin/env bash
set -euo pipefail

readonly ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

usage() {
  echo "Usage: $0 <skill-name>" >&2
  echo "Allowed skills: publish-html, triple-review, transcribe-parakeet, obs-back-to-default, reddit-verdict" >&2
}

if [[ $# -ne 1 ]]; then
  usage
  exit 64
fi

readonly skill_name=$1
case "$skill_name" in
  publish-html|triple-review|transcribe-parakeet|obs-back-to-default|reddit-verdict)
    ;;
  *)
    echo "Error: unknown skill: $skill_name" >&2
    usage
    exit 64
    ;;
esac

readonly source_dir="$ROOT/skills/$skill_name"
if [[ ! -f "$source_dir/SKILL.md" ]]; then
  echo "Error: skill source is incomplete: $source_dir" >&2
  exit 1
fi

if [[ -n ${CLAUDE_SKILLS_DIR:-} ]]; then
  skills_dir=$CLAUDE_SKILLS_DIR
elif [[ -n ${HOME:-} ]]; then
  skills_dir="$HOME/.claude/skills"
else
  echo "Error: set CLAUDE_SKILLS_DIR or HOME" >&2
  exit 1
fi

mkdir -p "$skills_dir"
staging_dir=$(mktemp -d "$skills_dir/.install-$skill_name.XXXXXX")
trap 'rm -rf -- "$staging_dir"' EXIT

mkdir "$staging_dir/$skill_name"
cp -R "$source_dir/." "$staging_dir/$skill_name/"

readonly destination="$skills_dir/$skill_name"
rm -rf -- "$destination"
mv "$staging_dir/$skill_name" "$destination"

echo "Installed $skill_name to $destination"
