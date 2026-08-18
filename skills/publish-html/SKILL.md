---
name: publish-html
description: Publish a local HTML file to Cloudflare Pages and return a shareable URL. Use when the user asks to publish, deploy, or share an HTML report or standalone page.
---

# Publish HTML

Turn a local HTML artifact into a Cloudflare Pages URL with one command.

## Prerequisites

- Install Wrangler: `npm install --global wrangler`
- Authenticate: `wrangler login` or set `CLOUDFLARE_API_TOKEN`
- Create a Pages project once: `wrangler pages project create "$CF_PAGES_PROJECT" --production-branch main`
- Set `CF_PAGES_PROJECT` to that project name

## Workflow

1. Confirm the requested HTML file exists.
2. Ask whether the page should be public or use a casual access gate.
3. For a public page, run:

```bash
bash "${CLAUDE_SKILL_DIR}/publish.sh" "/absolute/path/report.html" report-slug --public
```

4. For a casually gated page, let the script generate a random one-time access code:

```bash
bash "${CLAUDE_SKILL_DIR}/publish.sh" "/absolute/path/report.html" report-slug --gate
```

5. Return the deployment URL and, for a gated page, the generated access code. Tell the user not to reuse that code as an account password.

## Behavior

- The slug becomes a Cloudflare Pages branch name.
- Reusing a slug creates a new deployment for the same branch.
- If no slug is supplied, the script generates one.
- `--dry-run <directory>` builds the deployment artifact without calling Wrangler.
- The caller must choose exactly one access mode: `--public` or `--gate`.
- Gated pages decode the original document as UTF-8, preserving non-ASCII content.

## Security Boundary

The optional gate deters casual access only. The script generates a random throwaway code to avoid inviting password reuse, but the payload is encoded, not encrypted, and remains recoverable from page source. Never publish credentials, customer data, private keys, or other sensitive material with this script. Use real server-side access control for sensitive pages.
