# Five AI Skills I Actually Use (One of Them Just Fixes OBS)

*The useful part of an AI skill isn't the clever prompt. It's the operational memory around it: the tools, the order they run in, the failure modes, and the checks you'd otherwise rebuild from scratch every time.*

The most useful thing my AI agent did for me recently wasn't writing code or analyzing a market.

It told me to close OBS.

Then it restored a recording setup I'd already spent hours debugging: scene files, profile settings, Linux audio config, microphone gain, and the checks that tell me whether the repair actually worked.

That sounds comically specific. It's also the point of this post.

I use **skills** to turn repeated instructions into reusable agent workflows. In Claude Code, a skill is a directory with a required `SKILL.md` file and optional scripts, references, or examples:

```text
my-skill/
  SKILL.md          # when to use it and what procedure to follow
  scripts/          # deterministic work the agent can run
  examples/         # optional output contracts
```

Claude can load a skill when my request matches its description, or I can invoke it directly with `/skill-name`.

This is also where a skill differs from a plain shell script. The script just runs. The skill is the layer around it: it reads a plain-English request, gathers the right inputs, picks the correct mode, runs the script, reads the result, and knows when to stop or ask me a question.

Not every task needs that layer. But the five below have earned a permanent spot in my setup.

One of them also shows why Bright Data is a much stronger foundation for Reddit research than scraping a few visible comments in a browser. I'll get to that after the OBS panic button.

## If you're new to Claude Code skills

Personal skills live at `~/.claude/skills/<skill-name>/SKILL.md` and are available across projects. Project-specific skills live under `.claude/skills/` inside a repository.

The companion repository includes a small allowlisted installer. From the repository root:

```bash
bash scripts/install-skill.sh publish-html
```

Then open Claude Code and type:

```text
/publish-html
```

Replace `publish-html` with any of the other four names. If `~/.claude/skills/` already existed, Claude Code usually detects the new `SKILL.md` during the session. If the top-level directory didn't exist when Claude started, restart it once.

## When should a prompt become a skill?

I create one when several of these are true:

- I repeat the task.
- The order of operations matters.
- It touches tools, files, APIs, or local infrastructure.
- A plausible-looking wrong result is expensive.
- I already learned the failure modes the hard way.
- I can define the output and verify at least part of it.

That last point matters. Some workflows can be verified mechanically. A deployment either returns a URL or it doesn't. Restored files can be compared byte for byte. Other workflows, like editorial review or Reddit research, produce evidence for human judgment rather than mathematical proof. A good skill should say which kind it is.

## 1. Publish HTML: remove the embarrassing final mile

I generate a lot of standalone HTML: research reports, visual explainers, one-off pages. The agent can build a polished artifact, then proudly tell me:

> It is at `/some/local/path/report.html`.

Excellent. I can share it with every person currently using my laptop.

My `publish-html` skill turns that local file into a Cloudflare Pages URL. The script validates the source, normalizes a branch-safe slug, deploys with Wrangler, and pulls the resulting URL out of Wrangler's output.

```bash
CF_PAGES_PROJECT=my-pages \
bash skills/publish-html/publish.sh report.html campaign-analysis --public
```

The useful part isn't the command. It's that Claude owns the whole handoff: it asks whether the artifact should be public, verifies the file, picks or confirms a slug, runs the right mode, and hands back the URL.

There's also a casual gate mode. It generates a random 128-bit access code instead of asking for a reusable password. The code isn't embedded in plaintext, but the page payload is still only encoded, not encrypted, so anyone who opens the page source can recover the content. It's an unlisted-door sign, not real access control, and I never use it for secrets or customer data.

**Why I use it:** I want "another human can open it" to be part of the deliverable, not a separate deployment chore.

## 2. Triple Review: three critics, then one list

The thing that made an artifact is a bad final reviewer, because it remembers what it meant to say.

My `triple-review` skill sends the complete artifact to three reviewers running in parallel:

- A skeptical reader looks for unsupported claims, filler, and reasons to close the tab.
- A domain expert attacks technical accuracy and missing constraints.
- A target reader asks whether the thing is useful to the person it claims to serve.

They don't see each other's findings. That cuts down on one confident opinion anchoring the next, but it isn't statistical independence. Three runs of the same model can still share the same blind spots.

Then the main agent merges duplicates and ranks everything:

```text
P0: factually wrong, unsafe, trust-destroying, or release-blocking
P1: materially weakens the artifact
P2: useful polish
```

Agreement raises my confidence that a problem is real. It doesn't turn a typo into a release blocker.

This article went through that process. The reviewers caught three problems that weren't cosmetic: two printed commands pointed at files that didn't exist, the public OBS package did less than the prose claimed, and the Bright Data section never explained why Bright Data was doing the hard part. Those findings changed both the code and this draft.

That's the value for me. I don't get three essays from three bots. I get one deduplicated list with evidence and severity.

## 3. Transcribe Parakeet: a local text layer for every video

A YouTube recording isn't just a video. It's also a transcript, captions, searchable notes, and raw material for later posts.

My `transcribe-parakeet` skill builds those assets locally, without sending the recording to a hosted speech API.

In plain terms: FFmpeg converts the recording into the audio format the model wants. The helper splits long audio into short pieces so inference stays bounded. A local Parakeet model transcribes each piece, and the helper stitches the word timings back onto one continuous timeline.

```text
audio or video
  -> FFmpeg: local-only, 16 kHz mono WAV
  -> chunks, 60 seconds by default
  -> Parakeet TDT inference with word timestamps
  -> cumulative offsets from each chunk's measured duration
  -> transcript, timestamped text, words.tsv, and captions.srt
```

SRT is the default caption format. VTT is optional. `summary.txt` holds run metadata like duration, paths, and chunk count. It isn't an AI-written summary of the recording.

The repository now ships the small Rust binary's source instead of assuming it exists in my private cache. The dependency is pinned to `transcribe-rs` 0.3.3:

```bash
cargo build --release --manifest-path skills/transcribe-parakeet/Cargo.toml
python3 skills/transcribe-parakeet/scripts/transcribe_parakeet.py recording.mkv \
  --captions both
```

You still need FFmpeg and a local Parakeet model. My machine reuses the int8 model Handy already installed; another machine can pass explicit `--model-dir` and `--binary` paths.

The public version also puts the privacy promise in the code. FFmpeg inputs are restricted to local protocols, output directories are mode `0700`, files are mode `0600`, generated media is ignored by Git, stale caption files get removed on reruns, and raw WAV chunks are kept only with `--keep-chunks`.

**What I use it for:** YouTube transcripts, subtitle files, and turning spoken ideas into searchable text. Local doesn't mean accurate, so I still check names, numbers, and captions before publishing.

## 4. OBS Back to Default: a machine-specific panic button

Now we can close the loop from the opening.

My recording stack is OBS plus PipeWire, WirePlumber, ALSA, a Yeti Nano, a Brio mic, NVENC, scene-level sources, and global audio devices. Each layer is reasonable. Together they can produce wonderfully unreasonable failures.

My private setup has known-good values: 1080p30 NVENC at 6000 kbps, MKV recording, and Yeti hardware gain at 32 out of 50. My notes also record a duplicate-capture bug where OBS opened the Yeti as both a scene source and the global auxiliary input. In that incident, roughly 41 percent of audio frames dropped.

The private skill doesn't ask Claude to rediscover any of that. It checks that OBS is closed, restores my known-good files and WirePlumber override, runs my private audio recovery script, verifies the hardware gain, checks the duplicate source, and tells me to make a short test recording.

The public repository can't safely hold that whole machine state. OBS scenes can include private browser-source URLs, profiles can contain streaming credentials, and my device identifiers are no use to anyone else.

So the public package ships the reusable frame instead:

```bash
OBS_SCENE_FILE=Main.json \
OBS_PROFILE_NAME=Recording \
bash skills/obs-back-to-default/scripts/restore.sh
```

It restores and byte-verifies a private snapshot containing the scene collection, `basic.ini`, `global.ini`, and an optional WirePlumber file. It skips `service.json` on purpose. It can then run a private machine-specific audio hook, but only if that hook is a regular non-symlink executable owned by the current user and not writable by anyone else.

So the article and the public code have different jobs. The article shows how specific my real skill is. The repository gives you a safe frame for capturing your own known-good state without publishing mine.

This is the example I want non-technical founders to steal. Your version might reset a scanner, rebuild a client's Friday folder structure, verify a campaign launch, or restore a demo environment. The leverage isn't in copying my microphone gain. It's in saving the weird procedure that only you currently remember.

**Why it's valuable to me:** it turns a stressful, open-ended debugging session into a repair I can run on command.

## 5. Reddit Verdict: Bright Data turns messy threads into structured evidence

The fifth skill isn't mine. It's published in Bright Data's Automation Library and downloaded from a ToolMonsters Gist. The repository vendors the exact upstream file and pins its SHA-256, so readers get the same skill the library links to.

The question it answers is a good one:

> What do people on Reddit keep saying about this product, especially when they explain why they switched or left?

This is where Bright Data isn't a replaceable footnote. The skill uses Bright Data MCP's `search_engine` to find relevant threads and the `social` group's `web_data_reddit_posts` tool to pull structured Reddit data. In the payload the skill describes, that includes the post plus comments, authors, dates, votes, replies, and community metadata.

For this job, that beats hand-scraping a few pages in a browser. Bright Data handles the proxy rotation, the anti-bot layer, and the parser maintenance, then hands back machine-readable data the agent can compare across threads. Its official Reddit Scraper API docs describe on-demand structured posts and comments rather than cached review summaries.

Claude Code setup is one command, once you have a Bright Data account and API key:

```bash
claude mcp add --transport sse brightdata \
  "https://mcp.brightdata.com/sse?token=<YOUR_API_KEY>&groups=social"
claude mcp list
```

The token is a secret. Run that locally and never paste a real token into a repo, an article, a screenshot, or a shared shell transcript. Bright Data's current docs say the `social` group exposes the structured Reddit tool; usage and billing follow the account's MCP terms.

Once it's connected, the skill searches several natural-language variations, checks the subreddit and product name, reads four to six relevant threads when they exist, and looks for recurring themes. It keeps dates, partial-comment coverage, switching stories, and dissent visible.

The library's published Clay demo makes the output concrete. It reports six threads across three sales subreddits, with learning curve and pricing coming up again and again. It includes positive dissent, and it says out loud that the largest thread reported 62 comments while only 16 came back. That's a better research artifact than a smooth paragraph that hides its sample.

But it's still a sample. Reddit usernames aren't verified customer records, search-ranked threads aren't a representative survey, and recurrence doesn't prove the authors are independent. I treat the verdict as research triage, keep the source URLs and dates, and verify anything consequential myself. Anonymous allegations about paid promotion stay allegations, not facts.

**Why it's valuable to me:** Bright Data does the hard collection and structuring. The skill supplies the research procedure. I still own the judgment.

## Why these are skills instead of five favorite prompts

The five workflows look unrelated, but they share a shape:

```text
natural-language trigger
  -> gather inputs
  -> choose tools and sequence
  -> run deterministic work where possible
  -> respect known failure modes
  -> return evidence or a verified artifact
```

A favorite prompt captures what I want. A useful skill also captures how my environment works, what can go wrong, what has to stay private, and what evidence the agent needs before it claims success.

For content work, that's publishing, review, transcription, recording recovery, and product research. The same pattern fits founder work too: lead qualification, support escalation, invoice checks, hiring scorecards, release checklists, weekly reporting.

At the start of this post, my agent told me to close OBS. That wasn't a failure of intelligence. It was intelligence aimed at the right place: the boring prerequisite that would otherwise undo every later step the moment OBS quit.

The five sanitized skills, the supporting code, the security notes, and the tests are here:

**[github.com/yaronbeen/my-top-5-ai-skills](https://github.com/yaronbeen/my-top-5-ai-skills)**

If you build your first skill this week, don't start with the most impressive thing an agent could theoretically do. Start with the annoying task you've already explained twice, debugged three times, and will hit again next week.

That's usually where the time actually goes.

## Sources

- [Claude Code skills documentation](https://code.claude.com/docs/en/skills)
- [Bright Data MCP for Claude Code](https://docs.brightdata.com/ai/mcp-server/integrations/claude-code)
- [Bright Data MCP tools](https://docs.brightdata.com/ai/mcp-server/tools)
- [Bright Data Reddit Scraper API](https://docs.brightdata.com/datasets/scrapers/reddit/introduction)
- [Reddit Verdict skill page](https://brightdata-automation-library.onrender.com/skill-reddit-verdict.html)
