#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: publish.sh <file.html> [slug] (--public | --gate) [--dry-run <directory>]

Environment:
  CF_PAGES_PROJECT  Required for a real deployment.
EOF
}

PUBLIC=false
GATED=false
FILE=""
SLUG=""
DRY_RUN_DIR=""

while (($#)); do
  case "$1" in
    --public)
      PUBLIC=true
      shift
      ;;
    --gate)
      GATED=true
      shift
      ;;
    --dry-run)
      if (($# < 2)); then
        echo "Error: --dry-run requires an output directory" >&2
        exit 2
      fi
      DRY_RUN_DIR=$2
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Error: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -z "$FILE" ]]; then
        FILE=$1
      elif [[ -z "$SLUG" ]]; then
        SLUG=$1
      else
        echo "Error: unexpected argument: $1" >&2
        exit 2
      fi
      shift
      ;;
  esac
done

if [[ -z "$FILE" ]]; then
  usage >&2
  exit 2
fi

if [[ ! -f "$FILE" ]]; then
  echo "Error: file not found: $FILE" >&2
  exit 1
fi

if [[ "$PUBLIC" == "$GATED" ]]; then
  echo "Error: choose exactly one access mode: --public or --gate" >&2
  exit 2
fi

if [[ -z "$SLUG" ]]; then
  SLUG=$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')
fi

SLUG=$(printf '%s' "$SLUG" \
  | tr '[:upper:]' '[:lower:]' \
  | sed 's/[^a-z0-9-]/-/g; s/--*/-/g; s/^-//; s/-$//')

if [[ -z "$SLUG" ]]; then
  echo "Error: slug contains no usable characters" >&2
  exit 1
fi

TEMP_DIR=""
if [[ -n "$DRY_RUN_DIR" ]]; then
  DEPLOY_DIR=$DRY_RUN_DIR
  mkdir -p "$DEPLOY_DIR"
else
  TEMP_DIR=$(mktemp -d)
  DEPLOY_DIR=$TEMP_DIR
  trap 'rm -rf "$TEMP_DIR"' EXIT
fi

ACCESS_CODE=""
if [[ "$PUBLIC" == true ]]; then
  cp "$FILE" "$DEPLOY_DIR/index.html"
else
  ACCESS_CODE=$(python3 -c 'import secrets; print(secrets.token_hex(16))')
  python3 - "$FILE" "$DEPLOY_DIR/index.html" "$ACCESS_CODE" <<'PY'
import base64
import hashlib
import html
import sys

source_path, output_path, access_code = sys.argv[1:]
payload = base64.b64encode(open(source_path, "rb").read()).decode("ascii")
digest = hashlib.sha256(access_code.encode("utf-8")).hexdigest()

document = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Access required</title>
<style>
body{{font:16px system-ui,sans-serif;display:grid;place-items:center;min-height:100vh;margin:0;background:#f4f4f0;color:#181818}}
main{{width:min(24rem,calc(100% - 2rem));padding:2rem;background:white;border:1px solid #bbb;box-shadow:8px 8px 0 #181818}}
input,button{{box-sizing:border-box;width:100%;padding:.8rem;margin-top:.75rem;font:inherit}}
button{{background:#181818;color:white;border:0;cursor:pointer}}
#error{{color:#a40000;min-height:1.3rem}}
</style>
</head>
<body>
<main id="gate">
  <h1>Access required</h1>
  <p>This page uses a casual client-side gate.</p>
  <input id="access-code" type="password" autocomplete="off" aria-label="Access code">
  <button id="open" type="button">Open page</button>
  <p id="error" role="alert"></p>
</main>
<div id="content" hidden></div>
<script id="payload" type="text/plain">{html.escape(payload)}</script>
<script>
const expected = '{digest}';
const input = document.getElementById('access-code');
const open = async () => {{
  const bytes = new TextEncoder().encode(input.value);
  const hash = await crypto.subtle.digest('SHA-256', bytes);
  const actual = Array.from(new Uint8Array(hash), b => b.toString(16).padStart(2, '0')).join('');
  if (actual !== expected) {{
    document.getElementById('error').textContent = 'Incorrect passphrase';
    return;
  }}
  const binary = atob(document.getElementById('payload').textContent.trim());
  const decodedBytes = Uint8Array.from(binary, character => character.charCodeAt(0));
  const decoded = new TextDecoder('utf-8').decode(decodedBytes);
  document.open();
  document.write(decoded);
  document.close();
}};
document.getElementById('open').addEventListener('click', open);
input.addEventListener('keydown', event => {{ if (event.key === 'Enter') open(); }});
</script>
</body>
</html>'''

with open(output_path, "w", encoding="utf-8") as output:
    output.write(document)
PY
fi

if [[ -n "$DRY_RUN_DIR" ]]; then
  echo "Dry-run artifact: $DEPLOY_DIR/index.html"
  echo "Slug: $SLUG"
  if [[ "$GATED" == true ]]; then
    echo "Access code: $ACCESS_CODE"
  fi
  exit 0
fi

if [[ -z "${CF_PAGES_PROJECT:-}" ]]; then
  echo "Error: CF_PAGES_PROJECT is required for deployment" >&2
  exit 1
fi

if ! command -v wrangler >/dev/null 2>&1; then
  echo "Error: wrangler is not installed" >&2
  exit 1
fi

OUTPUT=$(wrangler pages deploy "$DEPLOY_DIR" \
  --project-name "$CF_PAGES_PROJECT" \
  --branch "$SLUG" 2>&1)
printf '%s\n' "$OUTPUT"

DEPLOY_URL=$(printf '%s\n' "$OUTPUT" \
  | grep -Eo 'https://[^[:space:]]+\.pages\.dev' \
  | head -n 1 || true)

if [[ -z "$DEPLOY_URL" ]]; then
  echo "Error: deployment finished but no Pages URL was found in Wrangler output" >&2
  exit 1
fi

echo "Published: $DEPLOY_URL"
echo "Slug: $SLUG"
if [[ "$PUBLIC" == true ]]; then
  echo "Access: public"
else
  echo "Access: casual client-side gate"
  echo "Access code: $ACCESS_CODE"
fi
