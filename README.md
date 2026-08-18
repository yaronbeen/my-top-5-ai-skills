# My Top 5 AI Skills

![License: MIT](https://img.shields.io/badge/license-MIT-blue)
![Built for Claude Code](https://img.shields.io/badge/built%20for-Claude%20Code-8A2BE2)
![Skills: 5](https://img.shields.io/badge/skills-5-informational)

Five agent skills I actually use with Claude Code, packaged so you can install and run them. They cover publishing, adversarial review, local transcription, OBS recovery, and Reddit product research.

## What is a skill?

In Claude Code, a skill is a folder with a required `SKILL.md` file and optional scripts or references. Claude loads it when your request matches its description, or you invoke it directly with `/skill-name`.

```text
skill-name/
  SKILL.md     # when to use it and the procedure to follow
  scripts/     # deterministic work the agent can run
  README.md    # human-facing docs (this repo adds one per skill)
```

The value isn't the prompt text. It's the tools, the order, the failure modes, and the checks that the agent no longer has to reconstruct each time. See the [Claude Code skills docs](https://code.claude.com/docs/en/skills) for the full standard.

## The five skills

| Skill | What it does | Main dependency |
|---|---|---|
| [Publish HTML](skills/publish-html/) | Deploys a standalone HTML file to Cloudflare Pages and returns a live URL | Node.js, Wrangler, Cloudflare Pages |
| [Triple Review](skills/triple-review/) | Runs three independent review lenses in parallel and merges them into one prioritized list | Claude Code subagents |
| [Transcribe Parakeet](skills/transcribe-parakeet/) | Turns a local audio or video file into a transcript, timestamps, and SRT/VTT, fully offline | Python 3, FFmpeg, Rust/Cargo, a local Parakeet model |
| [OBS Back to Default](skills/obs-back-to-default/) | Restores a private known-good OBS scene, profile, global config, and optional WirePlumber file | OBS Studio on Linux, Bash |
| [Reddit Verdict (Powered by Bright Data)](skills/reddit-verdict/) | Synthesizes recurring Reddit product feedback from real threads and comments | Bright Data MCP (`search_engine`, `web_data_reddit_posts`) |

Each skill folder has its own README with prerequisites, usage, and boundaries.

## Install

Claude Code discovers personal skills at `~/.claude/skills/<name>/SKILL.md`. From the repository root, install one allowlisted skill with a single command:

```bash
bash scripts/install-skill.sh publish-html
```

The installer copies the whole skill directory, including supporting scripts and provenance files, to `~/.claude/skills/publish-html/`. Set `CLAUDE_SKILLS_DIR` to target a different skills directory. Replace `publish-html` with any name from the table. Missing, multiple, unknown, and path-traversal inputs are rejected.

Claude Code watches existing skill directories for changes. Restart only if the top-level `~/.claude/skills/` directory did not exist when the session started. Invoke a skill by typing its name:

```text
/publish-html
```

## Setup

Two skills work as soon as you install them: `triple-review` runs on Claude Code subagents, and `reddit-verdict` only needs Bright Data (below). The other three need a few tools installed. Each skill's own README has the full details; the short version is here.

### Give this to your agent

Paste this into Claude Code (or any coding agent) to install and finish setup for you:

```text
Clone https://github.com/yaronbeen/my-top-5-ai-skills and install its skills into
my Claude Code personal skills directory. For each skill I name, run:
  bash scripts/install-skill.sh <name>

Then help me finish setup:
- publish-html: install wrangler, run `wrangler login`, create a Cloudflare Pages
  project, and set CF_PAGES_PROJECT to that project name.
- transcribe-parakeet: install ffmpeg and Rust, run
  `cargo build --release --manifest-path skills/transcribe-parakeet/Cargo.toml`,
  and ask me for the path to a local Parakeet TDT model.
- obs-back-to-default: set OBS_SCENE_FILE and OBS_PROFILE_NAME, tell me to close
  OBS, then run scripts/snapshot.sh to capture my known-good state.
- reddit-verdict: add Bright Data MCP and verify it with `claude mcp list`.

Never write my real Bright Data token into any file or commit.
```

### Publish HTML

```bash
npm install --global wrangler
wrangler login                       # or set the CLOUDFLARE_API_TOKEN env var
wrangler pages project create my-pages --production-branch main
export CF_PAGES_PROJECT=my-pages
```

The `--gate` mode is a casual deterrent, not encryption. Don't publish secrets with it.

### Transcribe Parakeet

```bash
sudo apt install ffmpeg               # or your platform's package manager
curl https://sh.rustup.rs -sSf | sh  # Rust and Cargo
cargo build --release --manifest-path skills/transcribe-parakeet/Cargo.toml
```

You also need a local Parakeet TDT model directory. Point at it with `--model-dir` or the `PARAKEET_MODEL_DIR` env var.

### OBS Back to Default

```bash
export OBS_SCENE_FILE="Main.json"      # basename only
export OBS_PROFILE_NAME="Recording"    # basename only
# close OBS first, then capture your known-good state
bash skills/obs-back-to-default/scripts/snapshot.sh
```

The snapshot is written outside this repository and is git-ignored. Keep it private; scene files can contain browser-source URLs.

### Reddit Verdict (Powered by Bright Data)

Create a Bright Data account and API key, then add the MCP server to Claude Code:

```bash
claude mcp add --transport sse brightdata \
  "https://mcp.brightdata.com/sse?token=<YOUR_API_KEY>&groups=social"
claude mcp list
```

The `social` group exposes Bright Data's structured Reddit tool. Keep the token out of source control. See the [Bright Data MCP tools reference](https://docs.brightdata.com/ai/mcp-server/tools) for account, usage, and billing details.

## Repository layout

```text
my-top-5-ai-skills/
  skills/
    publish-html/          # deploy HTML to Cloudflare Pages
    triple-review/         # three-reviewer merge
    transcribe-parakeet/   # local transcription (Python + Rust source)
    obs-back-to-default/   # OBS snapshot and restore
    reddit-verdict/        # exact upstream Bright Data skill + notes
  scripts/install-skill.sh # allowlisted one-skill installer
  tests/                   # behavior and public-safety checks
```

## Testing

```bash
bash tests/test_install_skill.sh
bash tests/test_publish_html.sh
bash tests/test_obs_scripts.sh
python3 -m unittest tests/test_transcribe_helpers.py tests/test_repository.py
```

The repository tests check skill metadata, portable path patterns, generated-output ignore rules, secret-shaped assignments, and the pinned Reddit Verdict hash. Maintainers can pass private terms at test time through `PUBLIC_REPOSITORY_PRIVATE_DENYLIST` without storing them in the public test source.

## Security

See [`SECURITY.md`](SECURITY.md) for what is kept out of this repository and the limits of the Publish HTML gate.

## Upstream credit

The [`reddit-verdict`](skills/reddit-verdict/) directory holds the exact skill downloaded from Bright Data's public [Reddit Verdict skill](https://brightdata-automation-library.onrender.com/skill-reddit-verdict.html) through a [ToolMonsters Gist](https://gist.github.com/ToolMonsters/84a4b926a148716a0ff28951642efbbf). Its revision and SHA-256 are recorded in [`skills/reddit-verdict/UPSTREAM.md`](skills/reddit-verdict/UPSTREAM.md), and a test pins that hash so the file cannot drift. `SKILL.md` is left byte-for-byte unchanged; the "Powered by Bright Data" name and the usage notes live in the skill's [README](skills/reddit-verdict/README.md).

## License

MIT. See [`LICENSE`](LICENSE).
