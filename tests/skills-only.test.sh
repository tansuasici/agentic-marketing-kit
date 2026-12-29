#!/usr/bin/env bash
#
# skills-only.test.sh — install.sh --skills-only, its upgrade and its uninstall
#
# Usage: bash tests/skills-only.test.sh
#        DESIGN_KIT=/path/to/agentic-design-kit bash tests/skills-only.test.sh
#
# The design kit is faked by the files that make a normal install refuse; with
# DESIGN_KIT set, its real installer runs too.
#
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

KIT="$PWD"
HOME_REL=".agents/kits/marketing-kit"
pass=0; fail=0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n%s\n' "$1" "$2"; }
check() {  # LABEL COMMAND…
  local label="$1" out; shift
  if out=$("$@" 2>&1); then ok "$label"; else bad "$label" "  failed: $* $out"; fi
}
fresh_dir() { mktemp -d "$work/repo.XXXXXX"; }
snapshot() { (cd "$1" && find . \( -type f -exec cksum {} + \) -o \( -type l -exec ls -l {} + \) | LC_ALL=C sort); }
same() { [ "$1" = "$2" ]; }
has() { [ -e "$1" ]; }
gone() { [ ! -e "$1" ] && [ ! -L "$1" ]; }
contains() { [[ "$1" == *"$2"* ]]; }
lacks() { ! grep -rnE "$@"; }
# kept DIR SNAPSHOT → every file in the snapshot is still there, byte for byte
kept() {
  local missing; missing=$(LC_ALL=C comm -13 <(snapshot "$1") <(printf '%s\n' "$2"))
  [ -z "$missing" ] || { echo "$missing"; return 1; }
}
install() { bash "$KIT/install.sh" "$@" 2>&1 </dev/null; }
uninstall() { bash "$KIT/uninstall.sh" "$@" 2>&1 </dev/null; }

# old_version DIR → the install looks like an older version's: one doc and one
# skill that differ but match the manifest, and a skill the kit no longer has.
old_version() {
  python3 - "$1" "$HOME_REL/manifest" <<'PY'
import hashlib, os, sys
root, manifest = sys.argv[1:]
rows = dict(reversed(l.rstrip("\n").split("  ", 1)) for l in open(os.path.join(root, manifest)))
for rel in (".agents/skills/brief/SKILL.md", ".agents/kits/marketing-kit/agent_docs/channels.md", ".agents/skills/retired/SKILL.md"):
    path = os.path.join(root, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        fh.write("old version\n")
    rows[rel] = hashlib.sha256(b"old version\n").hexdigest()
with open(os.path.join(root, manifest), "w") as fh:
    fh.write("".join(f"{h}  {r}\n" for r, h in sorted(rows.items())))
PY
}

echo "an empty project"
d=$(fresh_dir)
out=$(install "$d" --skills-only --dry-run)
check "dry run lists the files" contains "$out" "would write  .agents/skills/brief/SKILL.md"
check "dry run writes nothing" same "$(snapshot "$d")" ""
out=$(install "$d" --skills-only); code=$?
check "installs" same "$code" 0
check "writes only .agents/ and the map" same "$(cd "$d" && find . -mindepth 1 -maxdepth 1 | LC_ALL=C sort | tr '\n' ' ')" "./.agents ./MARKETING_MAP.md "
check "every skill is there" same "$(find "$d/.agents/skills" -name SKILL.md | wc -l)" "$(find .claude/skills -name SKILL.md | wc -l)"
before=$(snapshot "$d")
install "$d" --skills-only >/dev/null
check "a second run changes nothing" same "$(snapshot "$d")" "$before"
install "$d" --skills-only --upgrade >/dev/null
check "nor does --upgrade" same "$(snapshot "$d")" "$before"

echo "what the skills say"
S="$d/.agents"
check "slop-audit has the kit's prefix" grep -qx "name: marketing-slop-audit" "$S/skills/marketing-slop-audit/SKILL.md"
check "and no folder without it" gone "$S/skills/slop-audit"
check "no reference to the old name" lacks '(^|[^-[:alnum:]])slop-audit' "$S"
# shellcheck disable=SC2016  # the pattern wants a literal $ARGUMENTS
check "nothing points at Claude Code's files" lacks 'CLAUDE|\.claude/|\$ARGUMENTS|linear\.md|Claude Code|tests/' "$S" "$d/MARKETING_MAP.md"
check "nothing relies on the hooks or subagents" lacks '(slop-scan|claim-scan|channel-limits)`|publish-gate|brand-voice-reviewer|claim-checker|skeptical-buyer|bypassPermissions' "$S"
check "no slash commands" lacks '`/(brief|positioning)' "$S"
check "every path, rule and frontmatter holds" python3 - "$d" <<'PY'
import glob, os, re, sys
root = sys.argv[1]
kit = f"{root}/.agents/kits/marketing-kit"
bad = []
for path in glob.glob(f"{root}/.agents/skills/*/SKILL.md") + glob.glob(f"{kit}/*/*") + [f"{root}/MARKETING_MAP.md"]:
    text = open(path, encoding="utf-8").read()
    for ref in re.findall(r"\.agents/[\w./-]*\w/?", text):
        if not os.path.exists(os.path.join(root, ref)):
            bad.append(f"{path}: {ref}")
    if re.search(r"(?<!marketing-kit/)agent_docs/", text):
        bad.append(f"{path}: agent_docs/ with no kit path")
    if path.endswith("SKILL.md"):
        name = os.path.basename(os.path.dirname(path))
        front = text.split("---\n")[1].splitlines()
        if [line.split(":")[0] for line in front] != ["name", "description"] or front[0] != f"name: {name}":
            bad.append(f"{path}: frontmatter {front}")
        if text.count("\n## Kit rules\n") != 1:
            bad.append(f"{path}: needs one Kit rules section")
        for rule in re.findall(r"Kit rules → ([\w ]+)`", text):
            if f"- **{rule}.**" not in text:
                bad.append(f"{path}: no rule named {rule}")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
P="$S/skills/social-publish/SKILL.md"
check "social-publish says it is the gate" grep -q 'You are the gate' "$P"
check "and waits for a yes to the exact post" grep -q 'yes in this conversation to the exact post, channel and time' "$P"

echo "the helpers run from the project"
mkdir -p "$d/drafts/x"; printf 'A revolutionary release.\n' > "$d/drafts/x/a.md"
out=$(cd "$d" && python3 "$HOME_REL/lib/slop_scan.py" drafts/x/a.md "$HOME_REL/agent_docs/slop-signs.md" MARKETING_MAP.md)
check "slop_scan.py finds a hype word" contains "$out" "hype: revolutionary"
out=$(cd "$d" && python3 "$HOME_REL/lib/channel_limits.py" drafts/x/a.md drafts/x/a.md)
check "channel_limits.py counts the draft" contains "$out" "24/280"

echo "a project with its own files"
d=$(fresh_dir)
mkdir -p "$d/.claude/skills/mine" "$d/.agents/skills/brief" "$d/.agents/skills/other"
for f in AGENTS.md CLAUDE.md GEMINI.md MARKETING_MAP.md linear.md .claude/settings.json .claude/skills/mine/SKILL.md .agents/skills/brief/SKILL.md .agents/skills/other/SKILL.md; do
  printf 'mine: %s\n' "$f" > "$d/$f"
done
before=$(snapshot "$d")
out=$(install "$d" --skills-only)
check "AGENTS.md and every other file stay byte-identical" kept "$d" "$before"
check "warns about the user's brief skill" contains "$out" "WARNING: .agents/skills/brief/ is not this kit's"
check "the other skills install" has "$d/.agents/skills/social-post/SKILL.md"
install "$d" --skills-only --upgrade >/dev/null
check "--upgrade leaves them too" kept "$d" "$before"
uninstall "$d" --force >/dev/null
check "plain uninstall takes only the skills-only files" same "$(snapshot "$d")" "$before"

echo "next to the design kit"
d=$(fresh_dir); mkdir -p "$d/.claude/hooks" "$d/.agents/skills/design-slop-audit" "$d/.agents/kits/design-kit"
for f in DESIGN_MAP.md CLAUDE.md AGENTS.md .claude/hooks/motion-gate.sh .agents/skills/design-slop-audit/SKILL.md .agents/kits/design-kit/manifest; do
  printf 'design\n' > "$d/$f"
done
before=$(snapshot "$d")
install "$d" --skills-only >/dev/null; code=$?
check "installs" same "$code" 0
check "and leaves the design kit alone" kept "$d" "$before"
uninstall "$d" --skills-only --force >/dev/null
check "uninstall takes only this kit" same "$(snapshot "$d")" "$before"
if [ -n "${DESIGN_KIT:-}" ]; then
  d=$(fresh_dir); bash "$DESIGN_KIT/install.sh" "$d" >/dev/null 2>&1
  check "the real design kit is in place" has "$d/.claude/hooks/motion-gate.sh"
  before=$(snapshot "$d")
  install "$d" --skills-only >/dev/null; code=$?
  check "installs next to the real design kit" same "$code" 0
  check "and leaves it alone" kept "$d" "$before"
  uninstall "$d" --force >/dev/null
  check "plain uninstall leaves the real design kit as it was" same "$(snapshot "$d")" "$before"
else
  echo "  real design kit: skipped, DESIGN_KIT is not set"
fi

echo "next to this kit's full install"
d=$(fresh_dir); install "$d" >/dev/null; full=$(snapshot "$d")
install "$d" --skills-only >/dev/null
uninstall "$d" --skills-only --force >/dev/null
check "removing the skills leaves the full kit" same "$(snapshot "$d")" "$full"
install "$d" --skills-only >/dev/null; uninstall "$d" --force >/dev/null
check "removing the full kit keeps the map the skills read" has "$d/MARKETING_MAP.md"
check "and the skills" has "$d/.agents/skills/brief/SKILL.md"
check "but not its CLAUDE.md" gone "$d/CLAUDE.md"

echo "upgrade"
d=$(fresh_dir); install "$d" --skills-only >/dev/null; new=$(snapshot "$d"); old_version "$d"
before=$(snapshot "$d")
out=$(install "$d" --skills-only)
check "a plain run keeps the older files" same "$(snapshot "$d")" "$before"
check "and points at --upgrade" contains "$out" "--upgrade replaces it"
install "$d" --skills-only --upgrade --dry-run >/dev/null
check "--upgrade --dry-run changes nothing" same "$(snapshot "$d")" "$before"
install "$d" --skills-only --upgrade >/dev/null
check "--upgrade ends at a fresh install, the retired skill gone" same "$(snapshot "$d")" "$new"

echo "files the user changed"
printf 'my edit\n' >> "$d/.agents/skills/brief/SKILL.md"
printf 'my product\n' >> "$d/MARKETING_MAP.md"
before=$(snapshot "$d")
out=$(install "$d" --skills-only --upgrade)
check "--upgrade keeps them" same "$(snapshot "$d")" "$before"
check "and says so" contains "$out" "brief/SKILL.md was changed by you"
uninstall "$d" --dry-run >/dev/null
check "uninstall --dry-run changes nothing" same "$(snapshot "$d")" "$before"
uninstall "$d" >/dev/null
check "uninstall with no answer changes nothing" same "$(snapshot "$d")" "$before"
uninstall "$d" --force >/dev/null
check "uninstall keeps only them" same "$(cd "$d" && find . -type f | LC_ALL=C sort | tr '\n' ' ')" "./.agents/skills/brief/SKILL.md ./MARKETING_MAP.md "

d=$(fresh_dir); install "$d" --skills-only >/dev/null
uninstall "$d" --force --keep-project >/dev/null
check "--keep-project keeps an untouched map" same "$(cd "$d" && find . -type f)" "./MARKETING_MAP.md"

echo "the version file"
NUM=$(python3 -c 'import json; print(json.load(open("package.json"))["version"])')
VER="$HOME_REL/VERSION"
K="$work/oldkit"; mkdir "$K"   # an older kit: another number, one doc that differs
tar cf - install.sh uninstall.sh skills-only .claude agent_docs MARKETING_MAP.md VERSION | (cd "$K" && tar xf -)
echo "0.1.9 # x-release-please-version" > "$K/VERSION"
echo "older text" >> "$K/agent_docs/copywriting.md"
d=$(fresh_dir); bash "$K/install.sh" "$d" --skills-only >/dev/null
check "holds the number only" same "$(od -c < "$d/$VER")" "$(echo 0.1.9 | od -c)"
check "is in the manifest" grep -q "  $VER\$" "$d/$HOME_REL/manifest"
before=$(snapshot "$d")
install "$d" --skills-only >/dev/null
check "a plain run from a newer kit keeps the number and the older files" same "$(snapshot "$d")" "$before"
install "$d" --skills-only --upgrade --dry-run >/dev/null
check "--upgrade --dry-run changes nothing" same "$(snapshot "$d")" "$before"
install "$d" --skills-only --upgrade >/dev/null
check "--upgrade writes the new number" grep -qxF "$NUM" "$d/$VER"
uninstall "$d" --skills-only --force >/dev/null
check "uninstall leaves an empty folder" same "$(ls -A "$d")" ""

# 0.2.1 and earlier wrote no version file
d=$(fresh_dir); bash "$K/install.sh" "$d" --skills-only >/dev/null
rm "$d/$VER"; grep -v "  $VER\$" "$d/$HOME_REL/manifest" > "$work/m"; cp "$work/m" "$d/$HOME_REL/manifest"
before=$(snapshot "$d")
install "$d" --skills-only >/dev/null
check "a plain run doesn't guess a missing number" same "$(snapshot "$d")" "$before"
install "$d" --skills-only --upgrade >/dev/null
check "--upgrade adds it" grep -qxF "$NUM" "$d/$VER"
d=$(fresh_dir); install "$d" >/dev/null
check "a full install doesn't get the file" gone "$d/.agents"

echo "paths that lead outside"
d=$(fresh_dir); mkdir -p "$d/.claude/skills" "$d/.agents"; ln -s ../.claude/skills "$d/.agents/skills"
before=$(snapshot "$d"); install "$d" --skills-only >/dev/null; code=$?
check "a linked .agents/skills is refused" same "$code" 2
check "and nothing changed" same "$(snapshot "$d")" "$before"
d=$(fresh_dir); mkdir -p "$d/.claude/skills"; ln -s .claude "$d/.agents"
before=$(snapshot "$d"); install "$d" --skills-only >/dev/null; code=$?
check "a linked .agents is refused" same "$code" 2
check "and nothing changed there either" same "$(snapshot "$d")" "$before"
d=$(fresh_dir); mkdir -p "$d/.claude/skills/brief" "$d/.agents/skills"; ln -s ../../.claude/skills/brief "$d/.agents/skills/brief"
install "$d" --skills-only >/dev/null
check "one linked skill folder is skipped, not written through" same "$(ls -A "$d/.claude/skills/brief")" ""
d=$(fresh_dir); install "$d" --skills-only >/dev/null
printf 'keep\n' > "$d/precious.txt"
h=$(python3 -c 'import hashlib; print(hashlib.sha256(b"keep\n").hexdigest())')
printf '%s  precious.txt\n%s  .agents/skills/../../precious.txt\n' "$h" "$h" >> "$d/$HOME_REL/manifest"
uninstall "$d" --force >/dev/null
check "a manifest line outside .agents/ is ignored" has "$d/precious.txt"

echo "flags and the npx entry point"
d=$(fresh_dir)
install "$d" --skills-only --force >/dev/null; code=$?
check "--force is refused" same "$code" 2
check "with nothing written" same "$(snapshot "$d")" ""
if command -v node >/dev/null 2>&1; then
  (cd "$d" && node "$KIT/bin/agentic-marketing-kit.js" init --skills-only) >/dev/null 2>&1
  check "cmk init --skills-only installs" has "$d/$HOME_REL/manifest"
  (cd "$d" && node "$KIT/bin/agentic-marketing-kit.js" uninstall --skills-only --force) >/dev/null 2>&1
  check "cmk uninstall --skills-only leaves an empty folder" same "$(ls -A "$d")" ""
fi
if command -v npm >/dev/null 2>&1; then
  mkdir "$work/npm"; d=$(fresh_dir)
  (cd "$work/npm" && npm pack --silent --ignore-scripts "$KIT" && tar xzf ./*.tgz) >/dev/null 2>&1
  (cd "$d" && node "$work/npm/package/bin/agentic-marketing-kit.js" init --skills-only) >/dev/null 2>&1
  check "the npm package installs the skills with the version" grep -qxF "$NUM" "$d/$VER"
fi
check "the npm package ships skills-only/" grep -q '"skills-only/"' package.json

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
