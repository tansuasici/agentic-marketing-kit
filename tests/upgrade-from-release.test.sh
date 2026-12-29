#!/usr/bin/env bash
#
# upgrade-from-release.test.sh — a project that installed the last release, under
# the kit's old name (claude-marketing-kit), still upgrades and uninstalls
#
# Usage: bash tests/upgrade-from-release.test.sh
#
# Needs the release's git tag; in a shallow clone, run `git fetch --tags` first.
#
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

KIT="$PWD"
RELEASE="v0.2.0"
pass=0; fail=0
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n%s\n' "$1" "$2"; }
check() { local label="$1" out; shift; if out=$("$@" 2>&1); then ok "$label"; else bad "$label" "  failed: $* $out"; fi; }
same() { [ "$1" = "$2" ]; }
files() { (cd "$1" && find . -type f ! -path './.kit-backup/*' | LC_ALL=C sort | tr '\n' ' '); }

if ! git rev-parse -q --verify "refs/tags/$RELEASE" >/dev/null; then
  echo "FAIL no $RELEASE tag here; run: git fetch --tags" >&2
  exit 1
fi
mkdir "$work/old"
git archive "$RELEASE" | tar -x -C "$work/old"

for own in no yes; do
  echo "$RELEASE, then this version (project has its own CLAUDE.md: $own)"
  d="$work/repo-$own"; mkdir "$d"
  if [ "$own" = yes ]; then printf 'my rules\n' > "$d/CLAUDE.md"; fi
  bash "$work/old/install.sh" "$d" >/dev/null 2>&1
  printf 'my map\n' > "$d/MARKETING_MAP.md"

  bash "$KIT/install.sh" "$d" --upgrade >/dev/null 2>&1; code=$?
  check "upgrade runs" same "$code" 0
  for dir in .claude/hooks .claude/skills .claude/agents agent_docs; do
    check "$dir is this version's" diff -r -x __pycache__ "$KIT/$dir" "$d/$dir"
  done
  if [ "$own" = yes ]; then check "the project's CLAUDE.md stays" same "$(cat "$d/CLAUDE.md")" "my rules"
  else check "CLAUDE.md is this version's" cmp "$KIT/CLAUDE.md" "$d/CLAUDE.md"; fi
  check "the map stays" same "$(cat "$d/MARKETING_MAP.md")" "my map"

  bash "$KIT/uninstall.sh" "$d" --force >/dev/null 2>&1; code=$?
  check "uninstall runs" same "$code" 0
  want="./MARKETING_MAP.md "
  if [ "$own" = yes ]; then want="./CLAUDE.md $want"; fi
  check "only the project's own files are left" same "$(files "$d")" "$want"
done

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
