# Publish HTML

Deploy a local HTML file to Cloudflare Pages and get back a live URL. Public or behind a casual access gate.

## What it does

The agent takes a local HTML artifact (a report, a visual explainer, a one-off page), validates it, normalizes a branch-safe slug, deploys it with Wrangler, and returns the resulting `*.pages.dev` URL. The point is to make "another person can open it" the final step of a workflow instead of a separate chore.

## When Claude uses it

When you ask to publish, deploy, or share an HTML report or standalone page.

## Prerequisites

- Node.js and Wrangler: `npm install --global wrangler`
- Cloudflare auth: `wrangler login`, or set `CLOUDFLARE_API_TOKEN`
- A Pages project, once: `wrangler pages project create "$CF_PAGES_PROJECT" --production-branch main`
- Set `CF_PAGES_PROJECT` to that project name

## Install

```bash
bash scripts/install-skill.sh publish-html
```

## Use

Public page (run from the repository root):

```bash
CF_PAGES_PROJECT=my-pages \
bash skills/publish-html/publish.sh report.html campaign-analysis --public
```

Casual gate (generates a random one-time access code and prints it):

```bash
CF_PAGES_PROJECT=my-pages \
bash skills/publish-html/publish.sh report.html campaign-analysis --gate
```

Build the deployment locally without calling Wrangler:

```bash
bash skills/publish-html/publish.sh report.html --public --dry-run ./out
```

When the skill is installed, the `SKILL.md` calls the script through `${CLAUDE_SKILL_DIR}/publish.sh`, so it resolves the same way regardless of the working directory.

## Options

| Flag | Meaning |
|---|---|
| `--public` | Deploy the file as-is. |
| `--gate` | Wrap the page in a client-side access code prompt. |
| `--dry-run <dir>` | Write the deployment artifact to `<dir>` and stop. |
| `[slug]` | Optional branch-safe slug. A random one is generated if omitted. |

You must choose exactly one of `--public` or `--gate`.

## Security boundary

The gate generates a random 128-bit code instead of asking for a reusable password, and it embeds only the code's SHA-256. It still is not access control: the page payload is base64-encoded, not encrypted, so anyone who opens the page source can recover the content. Treat gated pages as unlisted, not private. Never publish credentials or customer data with this script.

## See also

- [`SKILL.md`](SKILL.md) for the exact agent instructions
- [`publish.sh`](publish.sh) for the deploy script
