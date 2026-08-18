# My Top 5 AI Skills

Five practical agent skills I use for publishing, adversarial review, local transcription, OBS recovery, and Reddit product research.

This repository is the companion to the Substack draft in [`article/substack-draft.md`](article/substack-draft.md).

## Dependencies and Setup

| Skill | What it does | Dependency | Required setup |
|---|---|---|---|
| [`publish-html`](skills/publish-html/) | Deploys a standalone HTML file to Cloudflare Pages | Node.js, Wrangler, and Cloudflare Pages | Run `npm install --global wrangler`, authenticate with `wrangler login` or `CLOUDFLARE_API_TOKEN`, create a Pages project, and set `CF_PAGES_PROJECT` |
| [`triple-review`](skills/triple-review/) | Runs three independent review lenses and merges their findings | Claude Code with subagent support | Allow the skill to launch three independent review agents in parallel |
| [`transcribe-parakeet`](skills/transcribe-parakeet/) | Produces local transcripts, word timestamps, SRT, and optional VTT | Python 3, FFmpeg/FFprobe, Rust/Cargo, and a local Parakeet model | Build the vendored binary with `cargo build --release --manifest-path skills/transcribe-parakeet/Cargo.toml`; set model/binary overrides when needed |
| [`obs-back-to-default`](skills/obs-back-to-default/) | Restores a private known-good OBS scene, profile, global config, and optional WirePlumber file | OBS Studio on Linux and Bash | Set `OBS_SCENE_FILE` and `OBS_PROFILE_NAME`, close OBS, then create a private snapshot with the bundled `snapshot.sh` |
| [`reddit-verdict`](skills/reddit-verdict/) | Synthesizes recurring Reddit product feedback | Bright Data MCP `search_engine` and `web_data_reddit_posts` | Add Bright Data MCP with the `social` group, then verify it with `claude mcp list` |

## Install

Claude Code discovers personal skills at `~/.claude/skills/<name>/SKILL.md`. From the repository root, install exactly one allowlisted skill with one command:

```bash
bash scripts/install-skill.sh publish-html
```

The installer copies the complete skill directory, including supporting scripts and provenance files, to `~/.claude/skills/publish-html/`. Set `CLAUDE_SKILLS_DIR` to use another Claude Code skills directory. Replace `publish-html` with any skill name from the table; missing, multiple, unknown, and path-traversal inputs are rejected.

Claude Code watches existing skill directories for changes. Restart only if the top-level `~/.claude/skills/` directory did not exist when the session started. The invocation format is `/skill-name`; for example:

```text
/publish-html
```

## Why These Are Sanitized

The public versions are not raw copies of a live workstation. They intentionally remove:

- Personal home paths and account names
- Cloudflare project identifiers and access names
- OBS device serials and actual scene/profile snapshots
- Credentials, API tokens, and streaming configuration

The OBS scripts keep snapshots under `$HOME/.local/share/obs-back-to-default` by default, outside this repository. Do not commit OBS snapshots: scene collections can contain private browser-source URLs, and `service.json` can contain streaming credentials.

The optional HTML access gate generates a random throwaway code, but it remains only a casual deterrent. Its payload is encoded, not encrypted. Do not use it for sensitive data.

## Bright Data Setup

Create a Bright Data account and API key, then add the remote MCP server to Claude Code:

```bash
claude mcp add --transport sse brightdata \
  "https://mcp.brightdata.com/sse?token=<YOUR_API_KEY>&groups=social"
claude mcp list
```

Never commit or publish the real token. The `social` group exposes Bright Data's structured Reddit tool. Check the current [Bright Data MCP tools reference](https://docs.brightdata.com/ai/mcp-server/tools) for account, usage, and billing details.

## Test

```bash
bash tests/test_install_skill.sh
bash tests/test_publish_html.sh
bash tests/test_obs_scripts.sh
python3 -m unittest tests/test_transcribe_helpers.py tests/test_repository.py
```

The repository tests validate skill metadata, portable path patterns, generated-output ignores, and secret-shaped assignments. Maintainers can provide private terms at test time through `PUBLIC_REPOSITORY_PRIVATE_DENYLIST`; those terms are not stored in the public test source.

## Upstream Credit

The `reddit-verdict` directory contains the exact skill downloaded from Bright Data's public [Reddit Verdict skill](https://brightdata-automation-library.onrender.com/skill-reddit-verdict.html) through a [ToolMonsters Gist](https://gist.github.com/ToolMonsters/84a4b926a148716a0ff28951642efbbf). Its revision and SHA-256 are recorded in [`skills/reddit-verdict/UPSTREAM.md`](skills/reddit-verdict/UPSTREAM.md). [`skills/reddit-verdict/README.md`](skills/reddit-verdict/README.md) documents evidence and prompt-injection boundaries without modifying the upstream file.

## License

MIT. See [`LICENSE`](LICENSE).
