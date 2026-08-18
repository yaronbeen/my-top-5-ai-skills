#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/skills/publish-html/publish.sh"
FIXTURE="$ROOT/tests/fixtures/unicode-report.html"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Public dry run should preserve the source exactly.
CF_PAGES_PROJECT=test-project bash "$SCRIPT" "$FIXTURE" test-report --public --dry-run "$TMP/public"
cmp "$FIXTURE" "$TMP/public/index.html"

# The casual gate must generate a throwaway access code rather than accepting
# a reusable user password, and it must not embed that code in plaintext.
GATE_OUTPUT=$(CF_PAGES_PROJECT=test-project \
  bash "$SCRIPT" "$FIXTURE" test-report --gate --dry-run "$TMP/gated")
GATE_VALUE=$(printf '%s\n' "$GATE_OUTPUT" | grep -Eo 'Access code: [a-f0-9]{32}' | cut -d' ' -f3)
if [[ ! $GATE_VALUE =~ ^[a-f0-9]{32}$ ]]; then
  echo "Generated access code is missing or weak" >&2
  exit 1
fi
grep -q "TextDecoder('utf-8')" "$TMP/gated/index.html"
if grep -q "$GATE_VALUE" "$TMP/gated/index.html"; then
  echo "Access code leaked into generated HTML" >&2
  exit 1
fi
grep -q 'autocomplete="off"' "$TMP/gated/index.html"
if grep -q 'current-password' "$TMP/gated/index.html"; then
  echo "Gate invites users to reuse an account password" >&2
  exit 1
fi

# Access mode must be explicit so a report is not accidentally public or gated.
if CF_PAGES_PROJECT=test-project bash "$SCRIPT" "$FIXTURE" test-report --dry-run "$TMP/missing-mode"; then
  echo "Publish unexpectedly accepted a missing access mode" >&2
  exit 1
fi

# Missing source files must be rejected.
if CF_PAGES_PROJECT=test-project bash "$SCRIPT" "$TMP/missing.html" --public --dry-run "$TMP/missing-file"; then
  echo "Missing input file unexpectedly succeeded" >&2
  exit 1
fi

echo "publish-html tests passed"
