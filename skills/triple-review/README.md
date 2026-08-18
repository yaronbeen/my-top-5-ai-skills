# Triple Review

Run three independent reviewers over the same artifact, then merge their findings into one prioritized list. The thing that built the work should not be the only thing that grades it.

## What it does

The skill launches three review agents in parallel, each with a different lens. They do not see each other's findings. The main agent then merges duplicates, records which reviewers found each issue, and sorts everything by impact.

- **Skeptical reader**: unsupported claims, filler, buried conclusions, reasons to stop reading.
- **Domain expert**: factual errors, broken examples, missing constraints.
- **Target reader**: whether the artifact is useful to the person it claims to serve.

## When Claude uses it

When you ask to review an artifact before publishing or shipping: an article, a plan, code, a landing page, or marketing copy. Invoke it directly with `/triple-review`.

## Requirements

Claude Code with subagent support, so the three reviewers can run in parallel.

## Install

```bash
bash scripts/install-skill.sh triple-review
```

## Output

One deduplicated report, capped at 15 findings:

```text
P0: factually wrong, unsafe, trust-destroying, or release-blocking
P1: materially weakens the artifact
P2: useful polish
```

A verdict of `SHIP`, `FIX THEN SHIP`, or `NEEDS REWRITE`, plus a short "what's working" section.

## Honest limits

Running three reviewers in parallel reduces one confident opinion anchoring the next, but it is not statistical independence. Three runs of the same model can share the same blind spots. Agreement raises confidence that a problem is real; it does not by itself set severity. A minor issue found by all three is still minor.

## See also

- [`SKILL.md`](SKILL.md) for the review lenses, merge rules, and output contract
