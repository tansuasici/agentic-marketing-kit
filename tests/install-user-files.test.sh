#!/usr/bin/env bash
#
# install-user-files.test.sh — a full install, --upgrade and --force leave the
# user's files alone or back them up
#
# Usage: bash tests/install-user-files.test.sh
#
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

KIT="$PWD"
pass=0; fail=0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n%s\n' "$1" "$2"; }
check() { local label="$1" out; shift; if out=$("$@" 2>&1); then ok "$label"; else bad "$label" "  failed: $* $out"; fi; }
fresh_dir() { mktemp -d "$work/repo.XXXXXX"; }
snapshot() { (cd "$1" && find . -type f -exec cksum {} + | LC_ALL=C sort); }
same() { [ "$1" = "$2" ]; }
contains() { [[ "$1" == *"$2"* ]]; }
gone() { [ ! -e "$1" ]; }
install() { bash "$KIT/install.sh" "$@" 2>&1 </dev/null; }
# backups DIR REL → how many backups of REL there are; backed_up DIR REL TEXT → one holds TEXT
backups() { find "$1/.kit-backup" -path "*/$2" -type f 2>/dev/null | wc -l | tr -d ' '; }
backed_up() { local f; for f in "$1"/.kit-backup/*/"$2"; do [ "$(cat "$f")" = "$3" ] && return 0; done; return 1; }

echo "a CLAUDE.md that isn't the kit's"
for flag in "" --upgrade --force; do
  d=$(fresh_dir); printf '# CLAUDE.md\n\nmy rules\n' > "$d/CLAUDE.md"; before=$(cat "$d/CLAUDE.md")
  install "$d" >/dev/null
  out=$(install "$d" ${flag:+"$flag"})
  check "install, then install ${flag:-again}: kept" same "$(cat "$d/CLAUDE.md")" "$before"
  check "and says the kit's rules won't load" contains "$out" "your own CLAUDE.md was kept"
done
mv "$d/CLAUDE.md" "$d/CLAUDE.project.md"; install "$d" >/dev/null
check "moved to CLAUDE.project.md, the kit's goes in" cmp "$KIT/CLAUDE.md" "$d/CLAUDE.md"
check "and the user's rules stay in the overlay" same "$(cat "$d/CLAUDE.project.md")" "$before"

echo "kit files that differ"
for flag in --upgrade --force; do
  d=$(fresh_dir); install "$d" >/dev/null
  own=$(printf '# CLAUDE.md\n\n## Cardinal Rule: True and Specific\nold version, my edit')
  printf '%s\n' "$own" > "$d/CLAUDE.md"
  printf 'my skill\n' > "$d/.claude/skills/brief/SKILL.md"
  printf 'my map\n' > "$d/MARKETING_MAP.md"
  before=$(snapshot "$d")
  out=$(install "$d" "$flag" --dry-run)
  check "$flag --dry-run changes nothing" same "$(snapshot "$d")" "$before"
  check "and names the files it would replace" contains "$out" "would replace, saving the old one to .kit-backup/  CLAUDE.md"
  out=$(install "$d" "$flag")
  check "$flag replaces the kit's CLAUDE.md" cmp "$KIT/CLAUDE.md" "$d/CLAUDE.md"
  check "with the old one saved" backed_up "$d" CLAUDE.md "$own"
  check "a user's skill under the kit's name is saved" backed_up "$d" .claude/skills/brief/SKILL.md "my skill"
  check "and listed" contains "$out" "replaced  .claude/skills/brief/SKILL.md (old one: .kit-backup/"
  check "only files that differ are saved" same "$(find "$d/.kit-backup" -type f ! -name .gitignore | wc -l | tr -d ' ')" 2
  check "the map stays" same "$(cat "$d/MARKETING_MAP.md")" "my map"
  before=$(snapshot "$d"); install "$d" "$flag" >/dev/null
  check "a second $flag changes nothing" same "$(snapshot "$d")" "$before"
  printf 'my skill 2\n' > "$d/.claude/skills/brief/SKILL.md"; install "$d" "$flag" >/dev/null
  check "a later run keeps the earlier backup" same "$(backups "$d" .claude/skills/brief/SKILL.md)" 2
done
git -C "$d" init -q
check "git ignores the backups" same "$(git -C "$d" status --porcelain -- .kit-backup)" ""
bash "$KIT/uninstall.sh" "$d" --force >/dev/null 2>&1
check "uninstall leaves the backups" backed_up "$d" .claude/skills/brief/SKILL.md "my skill"

echo "settings.json"
d=$(fresh_dir); mkdir -p "$d/.claude"; mine='{"permissions": {"allow": ["Bash(ls)"]}}'
printf '%s\n' "$mine" > "$d/.claude/settings.json"
install "$d" >/dev/null
check "is saved before the hooks are merged in" backed_up "$d" .claude/settings.json "$mine"
check "and keeps the user's permissions" grep -q 'Bash(ls)' "$d/.claude/settings.json"
install "$d" --upgrade >/dev/null
check "no new backup when nothing is merged" same "$(backups "$d" .claude/settings.json)" 1
d=$(fresh_dir); install "$d" >/dev/null; install "$d" --upgrade >/dev/null
check "an untouched install makes no backup folder" gone "$d/.kit-backup"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
