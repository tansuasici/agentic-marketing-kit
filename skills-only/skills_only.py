"""skills_only.py — the --skills-only mode of install.sh and uninstall.sh

Usage: python3 skills_only.py install|uninstall KIT_DIR TARGET_DIR [--upgrade] [--dry-run] [--force]

Installs the kit's skills for agents that read .agents/skills/ (Codex,
Antigravity and others), with no hooks, agents or CLAUDE.md. Writes only:

  .agents/skills/<skill>/SKILL.md
  .agents/kits/marketing-kit/   agent_docs/, lib/ (two counters), VERSION, manifest
  MARKETING_MAP.md              from the template, only if there is none

The skills are written for Claude Code, so build() adapts them: paths, hook
and subagent mentions, and the rules from CLAUDE.md that hooks back up there
(rules.md, added to every skill). A sentence listed in EDITS that is no longer
in the source stops the install, so an edited skill can't ship half adapted.

The manifest holds "<sha256>  <path>" for each file written. A file whose
checksum no longer matches was changed by the user: it is never overwritten or
deleted. A file or skill folder not in the manifest is someone else's.
"""

import hashlib
import os
import re
import sys

KIT_HOME = ".agents/kits/marketing-kit"
SKILLS = ".agents/skills"
MANIFEST = KIT_HOME + "/manifest"
VERSION = KIT_HOME + "/VERSION"
MAP = "MARKETING_MAP.md"
# Skill names that another kit also uses get this kit's prefix, always.
RENAME = {"slop-audit": "marketing-slop-audit"}
HELPERS = ("slop_scan.py", "channel_limits.py")

COUNT = "python3 .claude/hooks/lib/channel_limits.py <file> <file>"
STEP5_OLD = (
    "For step 5, use the `channel-limits` hook's counts from the last write; if it didn't report "
    f"(no python3, or the file isn't a draft path), run `{COUNT}` and use that. "
    "Never estimate when a count is available."
)
STEP5_NEW = (
    f"For step 5, run `{COUNT}` after the last write and use its counts. If it can't run, count "
    "another way and say so. Never estimate when a count is available."
)

# Sentences that only hold with Claude Code's hooks and subagents.
EDITS = {
    "skills/campaign-report": [
        ("It closes the loop in `CLAUDE.md → The Loop`, and what it teaches", "What it teaches"),
    ],
    "skills/claim-audit": [
        ("The hooks catch shapes (a number with no row, an attributed quote). This skill does the part "
         "they can't: whether the row actually backs the sentence. The `claim-checker` agent gives a "
         "second check from a context that didn't write the draft.",
         "It finds the shapes (a number with no row, an attributed quote) and then judges whether the "
         "row actually backs the sentence."),
    ],
    "skills/competitor-brief": [],
    "skills/email-sequence": [
        ("`channel: email` keeps the `channel-limits` hook quiet: it has no email limits, and without",
         "`channel: email` keeps the length counter quiet: it has no email limits, and without"),
    ],
    "skills/landing-copy": [
        ("The output file is `$ARGUMENTS`, or", "The output file is the one the user names, or"),
        ("that Verification step 3 (limits) doesn't apply here", "that the length check doesn't apply here"),
    ],
    "skills/launch-plan": [
        ("so the `channel-limits` hook doesn't count", "so the length counter doesn't count"),
        ("or another that exists in `.claude/skills/`", "or another that exists in `.agents/skills/`"),
    ],
    "skills/repurpose": [(STEP5_OLD, STEP5_NEW)],
    "skills/seo-audit": [
        ("A hook's silence or an unread page is not a pass.", "An unread page is not a pass."),
    ],
    "skills/slop-audit": [
        ("The `slop-scan` hook counts list words, em-dashes and emoji bullets. This skill does the part "
         "it can't: the soft words in context, the structural tells, the competitor test and the fit with "
         "this product's voice. The `brand-voice-reviewer` agent gives a second read from a context that "
         "didn't write the draft.",
         "The `slop_scan.py` script counts list words, em-dashes and emoji bullets. This skill runs it and "
         "does the part it can't: the soft words in context, the structural tells, the competitor test and "
         "the fit with this product's voice."),
    ],
    "skills/social-post": [
        ("so the `channel-limits` hook counts it on every write", "so the length counter knows the channel"),
        (STEP5_OLD, STEP5_NEW),
    ],
    "skills/social-publish": [
        ("`CLAUDE.md → Publishing` and `CLAUDE.md → Approval Required` are the rules; read both first.",
         "`Kit rules → Publishing` and `Kit rules → Approval Required` below are the rules; read both first."),
        ("- **The chat comes first.** Ask even though `publish-gate` also asks. The hook's prompt shows only "
         "the first 280 characters of the top-level text, it can't read this conversation, it stays silent "
         "without `python3`, and `bypassPermissions` may skip its prompt. The prompt is a second check, not "
         "the approval.",
         "- **You are the gate.** Nothing technical stops a send here, so never make the call before the yes. "
         "If your agent shows its own tool prompt, that is a second check, not the approval. In a mode "
         "with no prompts, or a run with no one to answer, stop at step 5."),
        ("- **The gate is not an obstacle.** If `publish-gate` or the permission prompt says no, stop and report it.",
         "- **A no is final.** If the user, a tool prompt or the connector says no, stop and report it."),
        ("With none, stop and point to the README's \"Social media and video\" section.",
         "With none, stop and point to [the kit's README](https://github.com/tansuasici/agentic-marketing-kit"
         "#social-media-and-video-opt-in): the user adds a scheduler's MCP server in their agent's own settings."),
        ("because an ID alone doesn't tell `publish-gate` which channel this is",
         "because an ID alone doesn't show which channel this is"),
        ("The permission prompt may appear: its channel, time and text must match the block; if they don't, "
         "decline and report it.",
         "The call's channel, time and text must match the block; if they don't, don't send it, and report it."),
        ("the scheduler itself can send it without this gate", "the scheduler itself can send it without this check"),
    ],
    "skills/video-script": [
        ("it keeps `channel-limits` from counting", "it keeps the length counter from counting"),
    ],
    "agent_docs/channels.md": [
        ("Used by the `channel-limits` hook and the `social-post`", "Used by `lib/channel_limits.py` and the `social-post`"),
        ("so `.claude/hooks/channel-limits.sh` can count it after each write:", f"so `{COUNT}` can count it:"),
        ("The hook counts nothing in it", "The script counts nothing in it"),
        ("The hook reports the counted lengths even when they fit; use them for Verification step 3.",
         "The script reports the counted lengths even when they fit; use them for the length check."),
    ],
    "agent_docs/claims-and-evidence.md": [
        ("Used by `claim-audit`, the `claim-scan` hook and the `claim-checker` agent. This file expands the "
         "Cardinal Rule in `CLAUDE.md`.",
         "Used by `claim-audit`. This file expands the Cardinal Rule in each skill's `Kit rules`."),
        ("The order `claim-audit` and `claim-checker` follow:", "The order `claim-audit` follows:"),
        ("a number the agent estimated", "a number you estimated"),
        ("Hooks and agents grep for this literal string.", "The skills search for this literal string."),
    ],
    "agent_docs/positioning.md": [
        ("The copy hooks skip `research/`, since a brief quotes", "Skip `research/` in copy checks, since a brief quotes"),
    ],
    "agent_docs/slop-signs.md": [
        ("Used by `slop-audit`, the `slop-scan` hook and the `brand-voice-reviewer` agent.",
         "Used by `slop-audit` and `lib/slop_scan.py`."),
        ("A hook reads both.", "The script reads both."),
        ("so a hook can read them", "so the script can read them"),
        ("A hook can count some of these; a reviewer judges the rest.", "The script counts some of these; you judge the rest."),
        ("The `slop-scan` hook skips terms", "The script skips terms"),
        ("The hook skips blockquotes", "The script skips blockquotes"),
    ],
    "lib/slop_scan.py": [
        ("scanner behind .claude/hooks/slop-scan.sh", "scanner for the marketing-slop-audit skill"),
        ("Silence from this hook is not ", "Silence from this script is not "),
        ("# warn-only hook: never break the edit", "# warn-only: never break the run"),
    ],
    "lib/channel_limits.py": [
        ("scanner behind .claude/hooks/channel-limits.sh", "length counter for the marketing skills"),
        ("both together. tests/hooks/channel-limits.test.sh fails if they drift.", "both together."),
        ("counted by the hook.", "counted by the script."),
    ],
    MAP: [],
}

# Then these, in order, on every file.
REWRITES = [
    (r"From `\$ARGUMENTS` or the user's request", "From the user's request"),
    (r" \(`\$ARGUMENTS`\)", ""),
    (r"`CLAUDE\.md → ", "`Kit rules → "),
    (r"`/(brief|positioning)`", r"the `\1` skill"),
    (r"\.claude/hooks/lib/", KIT_HOME + "/lib/"),
    (r"(?<![\w/])agent_docs/", KIT_HOME + "/agent_docs/"),
    (r"(?<![\w-])(" + "|".join(RENAME) + r")(?![\w-])", lambda m: RENAME[m.group(1)]),
]


class Stop(Exception):
    pass


def read(path):
    with open(path, encoding="utf-8", newline="") as fh:
        return fh.read()


def adapt(key, text):
    for old, new in EDITS.get(key, []):
        if old not in text:
            raise Stop(f"{key}: a sentence EDITS replaces is gone from the source: {old[:70]!r}")
        text = text.replace(old, new)
    for pattern, new in REWRITES:
        text = re.sub(pattern, new, text)
    return text


def build(kit):
    """{target path: content} for everything but the map."""
    out = {}
    rules = adapt("rules", read(f"{kit}/skills-only/rules.md"))
    for name in sorted(os.listdir(f"{kit}/.claude/skills")):
        source = f"{kit}/.claude/skills/{name}/SKILL.md"
        if not os.path.isfile(source):
            continue
        text = adapt(f"skills/{name}", read(source))
        intro, mark, rest = text.partition("\n## ")
        if not mark:
            raise Stop(f"skills/{name}: no section to put the kit rules before")
        out[f"{SKILLS}/{RENAME.get(name, name)}/SKILL.md"] = f"{intro}\n{rules}## {rest}"
    for name in sorted(os.listdir(f"{kit}/agent_docs")):
        if name.endswith(".md"):
            out[f"{KIT_HOME}/agent_docs/{name}"] = adapt(f"agent_docs/{name}", read(f"{kit}/agent_docs/{name}"))
    for name in HELPERS:
        out[f"{KIT_HOME}/lib/{name}"] = adapt(f"lib/{name}", read(f"{kit}/.claude/hooks/lib/{name}"))
    # The number only; the kit's own file has a release-please comment after it.
    out[VERSION] = read(f"{kit}/VERSION").split()[0] + "\n"
    return out


def sha(data):
    return hashlib.sha256(data.encode("utf-8") if isinstance(data, str) else data).hexdigest()


def file_sha(path):
    """Checksum of a regular file; None for a link, a folder or nothing."""
    if os.path.islink(path) or not os.path.isfile(path):
        return None
    with open(path, "rb") as fh:
        return sha(fh.read())


def ours(rel):
    """The manifest is a file in the project, so its paths are checked, not trusted."""
    if rel == MAP:
        return True
    return rel.startswith((SKILLS + "/", KIT_HOME + "/")) and ".." not in rel.split("/") and rel != MANIFEST


def load_manifest(target):
    path = os.path.join(target, MANIFEST)
    if not os.path.isfile(path):
        return {}
    entries = {}
    for line in read(path).splitlines():
        m = re.fullmatch(r"([0-9a-f]{64})  (.+)", line)
        if m and ours(m.group(2)):
            entries[m.group(2)] = m.group(1)
    return entries


def check_links(target, paths):
    """A linked folder on the way would send writes and deletes outside .agents/."""
    seen = set()
    for rel in paths:
        parts = rel.split("/")[:-1]
        for i in range(1, len(parts) + 1):
            seen.add("/".join(parts[:i]))
    for rel in sorted(seen):
        path = os.path.join(target, rel)
        if rel.startswith(SKILLS + "/"):
            continue  # one skill's folder: handled as someone else's
        if os.path.islink(path) or (os.path.exists(path) and not os.path.isdir(path)):
            raise Stop(f"{rel} is a link or a file, not a folder. Nothing was changed.")


def write(target, rel, text):
    path = os.path.join(target, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def foreign_folder(target, rel, manifest):
    """A skill folder that was there before this kit."""
    if not rel.startswith(SKILLS + "/"):
        return False
    folder = rel.rsplit("/", 1)[0]
    path = os.path.join(target, folder)
    if os.path.islink(path):
        return True
    return os.path.lexists(path) and not any(p.startswith(folder + "/") for p in manifest)


def install(kit, target, upgrade, dry):
    files = build(kit)
    template = adapt(MAP, read(f"{kit}/{MAP}"))
    old = load_manifest(target)
    check_links(target, list(files) + [MANIFEST] + list(old))
    # A plain re-run keeps older skills, so it can't tell which number fits them.
    if not upgrade and os.path.isfile(os.path.join(target, MANIFEST)) and not os.path.lexists(os.path.join(target, VERSION)):
        del files[VERSION]
    new, warnings, changed = {}, [], 0
    say = (lambda verb, rel: print(f"  would {verb}  {rel}")) if dry else (
        lambda verb, rel: print(f"  {verb}  {rel}"))

    for rel, text in files.items():
        path = os.path.join(target, rel)
        want, have = sha(text), file_sha(path)
        if have == want and not os.path.islink(os.path.dirname(path)):
            new[rel] = want
            continue
        if foreign_folder(target, rel, old):
            warnings.append(f"{os.path.dirname(rel)}/ is not this kit's, so its skill was not installed. "
                            "Other skills of this kit mention that name.")
            continue
        if os.path.lexists(path):
            if rel not in old:
                warnings.append(f"{rel} is not this kit's file and was kept.")
                continue
            new[rel] = old[rel]
            if have != old[rel]:
                warnings.append(f"{rel} was changed by you and was kept.")
                continue
            if not upgrade:
                warnings.append(f"{rel} is from another version of the kit; --upgrade replaces it.")
                continue
        say("write", rel)
        changed += 1
        new[rel] = want
        if not dry:
            write(target, rel, text)

    # The map is the user's from the start: created once, never updated.
    if MAP in old:
        new[MAP] = old[MAP]
    if not os.path.lexists(os.path.join(target, MAP)):
        say("write", MAP)
        changed += 1
        new[MAP] = sha(template)
        if not dry:
            write(target, MAP, template)

    # Files an earlier version installed and this one doesn't.
    for rel in sorted(set(old) - set(new)):
        path = os.path.join(target, rel)
        if not os.path.lexists(path) or rel in files:
            continue
        if not upgrade:
            new[rel] = old[rel]
        elif linked_skill(target, rel) or file_sha(path) != old[rel]:
            warnings.append(f"{rel} is no longer in the kit; you changed it, so it was kept.")
        else:
            say("remove", rel)
            changed += 1
            if not dry:
                os.remove(path)
                prune(target, [rel])

    listing = "".join(f"{digest}  {rel}\n" for rel, digest in sorted(new.items()))
    path = os.path.join(target, MANIFEST)
    if not dry and (not os.path.isfile(path) or read(path) != listing):
        write(target, MANIFEST, listing)
    for w in warnings:
        print(f"  WARNING: {w}")
    print("" if changed else "  nothing to change\n")
    if dry:
        print("Dry run: nothing was changed.")
    else:
        print("Done. Ask your agent to use the brief skill; it fills MARKETING_MAP.md with you.\n"
              "There are no hooks in this mode: the skills carry the rules, and nothing enforces them.")


def linked_skill(target, rel):
    return rel.startswith(SKILLS + "/") and os.path.islink(os.path.join(target, os.path.dirname(rel)))


def prune(target, rels):
    """Remove the folders of these files, deepest first, once they are empty."""
    folders = set()
    for rel in rels:
        parts = rel.split("/")[:-1]
        for i in range(1, len(parts) + 1):
            folders.add("/".join(parts[:i]))
    for rel in sorted(folders, key=lambda r: -r.count("/")):
        path = os.path.join(target, rel)
        if os.path.isdir(path) and not os.path.islink(path) and not os.listdir(path):
            os.rmdir(path)


def uninstall(target, dry, force, keep_project):
    if not os.path.isfile(os.path.join(target, MANIFEST)):
        print(f"  nothing to remove: no {MANIFEST}")
        return
    old = load_manifest(target)
    check_links(target, list(old) + [MANIFEST])
    full_kit = os.path.exists(os.path.join(target, ".claude/hooks/claim-scan.sh"))
    remove = []
    for rel in sorted(old):
        path = os.path.join(target, rel)
        if not os.path.lexists(path):
            continue
        if rel == MAP and (keep_project or full_kit):
            print(f"  keep    {rel}")
        elif linked_skill(target, rel) or file_sha(path) != old[rel]:
            print(f"  keep    {rel} (changed since install)")
        else:
            print(f"  remove  {rel}")
            remove.append(rel)
    remove.append(MANIFEST)
    print(f"  remove  {MANIFEST}")
    if dry:
        print("\nDry run: nothing was removed.")
        return
    if not force:
        try:
            answer = input("\nProceed? [y/N] ")
        except EOFError:
            answer = ""
        if answer not in ("y", "Y", "yes"):
            print("Aborted.")
            return
    for rel in remove:
        os.remove(os.path.join(target, rel))
    prune(target, remove + list(old))
    print("\nRemoved.")


def main(argv):
    action, kit, target, *flags = argv
    dry = "--dry-run" in flags
    print(f"\nAgentic Marketing Kit, skills only: {action} → {target}" + ("  (dry run)" if dry else "") + "\n")
    if action == "install":
        install(kit, target, "--upgrade" in flags, dry)
    else:
        uninstall(target, dry, "--force" in flags, "--keep-project" in flags)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Stop as e:
        print(f"skills-only: {e}", file=sys.stderr)
        sys.exit(2)
