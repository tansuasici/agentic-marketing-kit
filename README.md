<p align="center">
  <img src="assets/logo.png" alt="Agentic Marketing Kit" width="160">
</p>

<h1 align="center">Agentic Marketing Kit</h1>

<p align="center">Market your own product with an AI agent: claims need a source, drafts are written per channel, and nothing is published without your approval.</p>

<p align="center">
  <a href="https://github.com/tansuasici/agentic-marketing-kit/blob/main/CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="https://www.npmjs.com/package/@tansuasici/agentic-marketing-kit"><img src="https://img.shields.io/npm/v/@tansuasici/agentic-marketing-kit?color=0f766e" alt="npm version"></a>
  <img src="https://img.shields.io/badge/license-MIT-0f766e" alt="MIT">
</p>

> **Status:** early, 0.x releases. Install with npx, from a clone or as
> a Claude Code plugin.

## The Problem

Out of the box, an AI agent writes marketing that sounds like every other
launch post. It will:
- Call the product "revolutionary", "seamless" and "game-changing"
- Invent a user count, a benchmark or a testimonial to fill a gap
- Write one post and cut it down for every channel
- Offer to publish before anyone has checked a claim

## The Solution

A `CLAUDE.md` ruleset, a positioning file and hooks that enforce one loop:

**Research → Position → Create → Gate → Measure**, every time.

The cardinal rule: **every claim traces back to a row in
`MARKETING_MAP.md → Evidence`.** A claim without one is marked `[NEEDS PROOF]`.

## Quick Start

From your product repo:

```bash
npx @tansuasici/agentic-marketing-kit init
```

Installed it as `claude-marketing-kit`? That was this kit's name up to 0.2.0.
Run the command above with `--upgrade`.

The rules and hooks run in Claude Code. Other agents can use
[the skills alone](#for-codex-antigravity-and-other-agents-skills-only).

Then start a session and run `/brief`: your agent reads the repo and
fills `MARKETING_MAP.md` (Product, Audience, Positioning, Voice) with you, one
section at a time. The map is read first every session.

### From a clone

```bash
git clone https://github.com/tansuasici/agentic-marketing-kit ~/agentic-marketing-kit
bash ~/agentic-marketing-kit/install.sh "$PWD"
```

### As a Claude Code plugin

Inside Claude Code:

```
/plugin marketplace add tansuasici/agentic-plugins
/plugin install marketing-kit@tansuasici
```

Installed the plugin as `claude-marketing-kit`? Run
`/plugin marketplace update claude-marketing-kit` and start a new session: the
plugin moves to its new name. That first session can start without the kit's
hooks; run `/reload-plugins` to load them.

The plugin brings the skills, agents and hooks. The kit's `CLAUDE.md` rules
don't load and nothing is added to your repo; at session start a hook tells
your agent where the `MARKETING_MAP.md` template is. To get the rules and the
map in your repo, use npx or the clone.

### For Codex, Antigravity and other agents (skills only)

Agents that read skills from `.agents/skills/` can use the kit's skills on
their own. One command, in any project:

```bash
npx @tansuasici/agentic-marketing-kit init --skills-only
```

It writes the 15 skills to `.agents/skills/`, the guides and two counting scripts
they use to `.agents/kits/marketing-kit/`, with the installed version number in
its `VERSION` file, and `MARKETING_MAP.md` if you don't have one. It never
touches `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.claude/` or `linear.md`, and it
works next to the other kits. Then ask your agent to use the `brief` skill.

**There are no hooks in this mode, so nothing blocks an unsourced claim or a
send.** The skills carry the rules instead: `social-publish` shows the exact
post, channel, account and time and waits for your yes, but only the agent
following its instructions enforces that. Keep your agent's own approval prompt
on for a scheduler connector.

- `slop-audit` is installed as `marketing-slop-audit`, because the Design Kit has a skill with the same name.
- A skill folder that isn't this kit's is never replaced; the installer warns and skips that skill.
- `init --skills-only --upgrade` updates the kit's files and the version number, and keeps any file you changed. `--dry-run` shows what would happen.
- `uninstall --skills-only` removes only the files listed in `.agents/kits/marketing-kit/manifest`, and keeps any you changed.

From a clone: `bash ~/agentic-marketing-kit/install.sh "$PWD" --skills-only`.

### Installer options

| Flag | Description |
|------|-------------|
| `--upgrade` | Update kit-managed files; one that differs is saved to `.kit-backup/` first |
| `--force` | Replace kit files that already exist, with the same backup |
| `--gitignore` | Keep the kit out of your repo |
| `--dry-run` | Print what would happen; change nothing |
| `--skills-only` | Install only the skills, under `.agents/`; takes `--upgrade` and `--dry-run` |

These work with `npx @tansuasici/agentic-marketing-kit init` and with
`install.sh`.

Your overlay (`MARKETING_MAP.md`, `CLAUDE.project.md`, `linear.md`) and a
`CLAUDE.md` that isn't the kit's are never overwritten. With your own
`CLAUDE.md` the kit's rules don't load: to use them, move yours to
`CLAUDE.project.md` and run the installer again. `npx @tansuasici/agentic-marketing-kit uninstall` (or
`bash ~/agentic-marketing-kit/uninstall.sh "$PWD"` from a clone) asks first, then
deletes the kit's files that are still identical to its own copy. A file that
differs, such as a `CLAUDE.md` you already had, is kept and listed.
The same goes for the overlay once you've written in it; `--keep-project` keeps
even its empty templates.

Requirements: bash, git and python3 (Node 18+ for npx).

### Next to another Agentic kit

The Design, Code and Research kits use the same `CLAUDE.md` and the same hook
names, so two full installs can't share a folder (`--skills-only` can). `install.sh` and `uninstall.sh` stop
and change nothing when they find one of those kits in the target folder.

Install this kit into a subfolder instead, and start your session in that
subfolder:

```bash
bash ~/agentic-marketing-kit/install.sh "$PWD/marketing"
cd marketing && claude
```

Hooks only run from the folder the session opened in. A session opened at the
repo root doesn't run the subfolder's hooks, so `claim-scan` won't stop a write
to `marketing/drafts/` from there.

Those kits have the same check on their main branches since 9 November 2026. A
copy from before that doesn't: its `install.sh` or `uninstall.sh` still replaces
or deletes this kit's files in this folder.

## Social media and video (opt-in)

Drafts are the default; the kit never needs an account. To publish, connect
your own scheduler and turn a channel on:

1. Add a scheduler MCP, for example Buffer: `claude mcp add --transport http buffer https://mcp.buffer.com/mcp`, then run `/mcp` to sign in.
2. Set `publish: on` for that channel in `MARKETING_MAP.md → Channels`.
3. Run `/social-publish <draft>`. It checks the draft, shows the exact text, channel, account and time, and sends only after your yes. One approval covers one post; `publish-gate.sh` blocks channels that are still `off` and asks again in the permission prompt.

Buffer takes no file uploads, so a video goes out through a link. Put the file on
a host you choose, at a public, direct, permanent HTTPS link, and list that link
under `media:` in the caption draft's frontmatter. The kit checks the link and
never uploads anything. A script with open marks stops the post. This hasn't been
tried with a real Buffer account yet.

Planned channels: X, LinkedIn, Instagram, Facebook, YouTube, TikTok.
`/video-script` writes the script, scene list and subtitles for any editing
tool. This kit doesn't edit or render the video; that is moving to a separate
Video Kit. The finished video goes out through `/social-publish` like any other
post, at a link you host.

## Hooks

| Hook | Event | Does |
|---|---|---|
| `session-start.sh` | SessionStart | Reports whether `MARKETING_MAP.md` is filled, shows Product and Positioning, lists `linear.md → Now`. |
| `prompt-router.sh` | UserPromptSubmit | Adds reminders for claims, channel limits and publishing. |
| `branch-protect.sh` | PreToolUse (Bash) | Blocks pushes to `main`/`master` and force-pushes. |
| `block-dangerous-commands.sh` | PreToolUse (Bash) | Blocks destructive shell commands, and writes to copy files with `>`, `>>`, `tee` or `sed -i`, which would skip `claim-scan` and `slop-scan`. Limits: `cp`, `mv`, `python`, `bash -c`, a script or a path built from a variable can still write without either hook seeing it. |
| `slop-scan.sh` | PostToolUse (Write, Edit) | Warns about hype words, filler phrases, soft-word clusters, em-dash density and emoji bullets in copy files, using `agent_docs/slop-signs.md` and `MARKETING_MAP.md → Banned words`. |
| `claim-scan.sh` | PreToolUse + PostToolUse (Write, Edit) | Blocks invented social proof in copy files (an attributed quote, `trusted by N teams`, `as seen on`) unless `MARKETING_MAP.md → Evidence` backs it or the line carries `[NEEDS PROOF]` / `[SLOT: …]`. After the write, warns about numbers, prices and superlatives with no Evidence row and counts open `[NEEDS PROOF]` marks. |
| `channel-limits.sh` | PostToolUse (Write, Edit) | Counts a draft against its channel's limits in `agent_docs/channels.md` (X links as 23 and emoji as 2, hashtag caps, the visible opening, YouTube title rules) and reports the counted lengths. The channel comes from `channel: x` frontmatter or the path (`drafts/x/`, `launch.linkedin.md`). |
| `publish-gate.sh` | PreToolUse (MCP tools) | Turns a scheduler call that publishes, schedules or queues a post into a permission prompt showing the channel, time and text; your answer is the approval for that one post. Denies it when the channel (or, if the call doesn't name one, every channel) has `publish: off` or there is no `MARKETING_MAP.md`. Drafts and ideas pass. Limits: Buffer's `channelId` doesn't name the service, so the channel is read from `metadata` keys or a `service` field when present; it can't read the conversation, and `bypassPermissions` mode may skip the prompt. |

## What's Inside

```
CLAUDE.md                 ruleset (tiered boot, the loop, cardinal rule, approvals, verification)
MARKETING_MAP.md          Product, Audience, Positioning, Voice, Banned words,
                          Evidence, Channels, Customer language, Learnings, Changes
CLAUDE.project.md         your project overlay (never touched by upgrades)
linear.md                 open work: Now / Next / Later (created on install)
.claude/hooks/            8 hooks + lib/
.claude/skills/           /brief (fills MARKETING_MAP.md with you),
                          /claim-audit (checks a draft's claims against Evidence)
                          /slop-audit (hype, filler, competitor test, voice)
                          /landing-copy (writes a landing page from the map)
                          /positioning (tests the position, proposes a new one)
                          /competitor-brief (one linked page per alternative)
                          /social-post (one post, one channel, counted)
                          /repurpose (rewrites one idea for another channel)
                          /video-script (one video: scenes, spoken lines, subtitles; no tool settings)
                          /email-sequence (one trigger, one goal, 5 emails at most)
                          /launch-plan (readiness, pieces, go/no-go, what to measure)
                          /voice-of-customer (users' words, verbatim, with source and permission)
                          /seo-audit (one page, every check says how it ran, no rank promises)
                          /campaign-report (numbers with sources, what can't be concluded, Learnings)
                          /social-publish (opt-in, one draft, your yes on the exact post, never sent twice)
.claude/agents/           brand-voice-reviewer (read-only second read of a draft, from a context that didn't write it)
                          claim-checker (read-only claim check of a draft against Evidence, from the same kind of context)
                          skeptical-buyer (read-only read as the person in Audience: where they'd stop, what goes unanswered)
.claude/settings.json     hook wiring and permissions
```

## Contributing

PRs welcome. Open an issue first for a new skill or channel.
Run `bash scripts/validate.sh` before you push; it runs the same checks as CI.
Releases follow [RELEASING.md](RELEASING.md).

## License

MIT. See [LICENSE](https://github.com/tansuasici/agentic-marketing-kit/blob/main/LICENSE).
