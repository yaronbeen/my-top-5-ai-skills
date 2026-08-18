# Agent Guide

## Start Here

Read the latest file in `handover/`, review P0 items in `TECH_DEBT.md`, and skim `LEARNINGS.md` before changing the collection.

## Purpose and Context

This public repository contains five sanitized, reusable AI-agent skills and a companion Substack article. It is intended for readers who want concrete examples of skills as executable operating procedures.

## Architecture and Design

```text
article/substack-draft.md
          |
          v
README.md + skills/<name>/SKILL.md
                     |
                     +--> optional scripts/
                     |
                     +--> tests/ verify behavior and public safety
```

Each skill must remain independently installable. Machine-specific state and credentials belong outside the repository.

## Decisions Log

| Date | Decision | Rationale |
|---|---|---|
| 2026-08-18 | Publish sanitized adaptations instead of raw live skills | Prevent disclosure of personal paths, project names, device serials, and private OBS state |
| 2026-08-18 | Keep OBS snapshots outside the repository | Scene and service files can contain private URLs or streaming credentials |
| 2026-08-18 | Mark the HTML gate as a casual deterrent | The payload is client-side encoded, not confidential |
| 2026-08-18 | Vendor Reddit Verdict verbatim and pin its SHA-256 | Ensure readers receive the exact linked upstream skill |

## Runbook and Operations

Run all tests:

```bash
bash tests/test_publish_html.sh
bash tests/test_obs_scripts.sh
python3 -m unittest tests/test_transcribe_helpers.py tests/test_repository.py
```

Before publishing, inspect `git diff`, run a secret scanner, and verify every documentation link.

## API References

- Cloudflare Wrangler Pages commands: <https://developers.cloudflare.com/pages/get-started/direct-upload/>
- Bright Data MCP: <https://docs.brightdata.com/api-reference/mcp/introduction>

## Project File Structure

- `article/`: Substack draft
- `skills/`: Five independently installable skills
- `tests/`: Script, behavior, and public-safety checks
- `handover/`: Session state for maintainers
- `LEARNINGS.md`: Durable project knowledge
- `TECH_DEBT.md`: Prioritized follow-up work

## References

- [`LEARNINGS.md`](LEARNINGS.md)
- [`TECH_DEBT.md`](TECH_DEBT.md)
- [`handover/`](handover/)
