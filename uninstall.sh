#!/usr/bin/env bash
#
# uninstall.sh — remove Agentic Marketing Kit from a product repo
#
#   bash uninstall.sh [TARGET_DIR] [flags]
#
# Removes the files the kit installs, and only while they are still identical to
# this checkout's copy: install.sh leaves a file you already had, so a different
# CLAUDE.md, skill or hook under the same name may be yours. It is kept and listed.
#
# Flags:
#   --dry-run        Show what would be removed; change nothing
#   --keep-project   Keep the overlay (CLAUDE.project.md, MARKETING_MAP.md, linear.md)
#                    even where it is still the empty template
#   --force          Remove without confirmation
#   --skills-only    Remove a --skills-only install: the files its manifest
#                    lists, except the ones you changed. Assumed when that is
#                    the only install here.
#
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
TARGET="$PWD"; DRYRUN=0; KEEP_PROJECT=0; FORCE=0; SKILLS_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRYRUN=1; shift ;;
    --keep-project) KEEP_PROJECT=1; shift ;;
    --force) FORCE=1; shift ;;
    --skills-only) SKILLS_ONLY=1; shift ;;
    -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "Unknown flag: $1" >&2; exit 2 ;;
    *) TARGET="$1"; shift ;;
  esac
done

TARGET="$(cd "$TARGET" 2>/dev/null && pwd || echo "$TARGET")"
if [ "$SRC" = "$TARGET" ]; then
  echo "uninstall: refusing to uninstall the kit from its own checkout." >&2
  exit 2
fi

# Without this kit's hooks here, a plain uninstall would delete a CLAUDE.md that
# isn't the kit's.
SKILLS_MANIFEST="$TARGET/.agents/kits/marketing-kit/manifest"
if [ -e "$SKILLS_MANIFEST" ] && [ ! -e "$TARGET/.claude/hooks/claim-scan.sh" ]; then SKILLS_ONLY=1; fi
if [ "$SKILLS_ONLY" = "1" ]; then
  command -v python3 >/dev/null 2>&1 || { echo "uninstall: --skills-only needs python3." >&2; exit 2; }
  args=(uninstall "$SRC" "$TARGET")
  [ "$DRYRUN" = "1" ] && args+=(--dry-run)
  [ "$FORCE" = "1" ] && args+=(--force)
  [ "$KEEP_PROJECT" = "1" ] && args+=(--keep-project)
  exec python3 "$SRC/skills-only/skills_only.py" "${args[@]}"
fi

# Files are removed by name, and another Claude kit uses the same names for its
# CLAUDE.md and hooks. Removing them here would switch that kit's checks off.
# Each kit is two files only it ships, as in install.sh.
for pair in DESIGN_MAP.md:.claude/hooks/motion-gate.sh .claude/hooks/secret-scan.sh:.claude/hooks/commit-gate.sh MANUSCRIPT_MAP.md:.claude/hooks/citation-gate.sh; do
  mark="${pair%%:*}"; hook="${pair#*:}"
  [ -e "$TARGET/$mark" ] && [ -e "$TARGET/$hook" ] || continue
  echo "uninstall: this folder also has another Claude kit ($mark and $hook). Nothing was removed." >&2
  echo "Both kits use CLAUDE.md and the same hook names, so this would delete that kit's rules and hooks too." >&2
  echo "To remove this kit and keep the other: move $mark out of the folder, rerun this with --keep-project (the overlay files are shared), move $mark back, then rerun the other kit's install.sh with --force (the Code kit's with --upgrade) to restore its files. MARKETING_MAP.md stays, so delete it if you no longer want it." >&2
  exit 2
done

# Kit-managed files, file by file, from the kit's own tree.
to_remove=(); changed=()
add() {  # add REL [KIT_COPY]
  [ -e "$TARGET/$1" ] || return 0
  if cmp -s "$SRC/${2:-$1}" "$TARGET/$1"; then to_remove+=( "$1" ); else changed+=( "$1" ); fi
}
add "CLAUDE.md"
while IFS= read -r f; do add "${f#"$SRC"/}"; done < <(
  find "$SRC/.claude/agents" "$SRC/.claude/hooks" "$SRC/.claude/skills" -type f 2>/dev/null | sort
)
if [ -d "$SRC/agent_docs" ]; then
  while IFS= read -r f; do add "${f#"$SRC"/}"; done < <(find "$SRC/agent_docs" -type f | sort)
fi
if [ "$KEEP_PROJECT" = "0" ]; then
  add "CLAUDE.project.md"
  # The empty task list 0.2.0 and older wrote; an upgrade leaves it as it is.
  if cmp -s "$SRC/templates/old/linear-0.2.0.md" "$TARGET/linear.md"; then to_remove+=( "linear.md" )
  else add "linear.md" "templates/linear.md"; fi
  # A --skills-only install next to this one still reads the map.
  [ -e "$SKILLS_MANIFEST" ] || add "MARKETING_MAP.md"
fi

# settings.json goes only if it is still exactly the kit's copy.
SETTINGS_NOTE=""
if [ -e "$TARGET/.claude/settings.json" ]; then
  if cmp -s "$SRC/.claude/settings.json" "$TARGET/.claude/settings.json"; then
    to_remove+=( ".claude/settings.json" )
  else
    SETTINGS_NOTE="  keep    .claude/settings.json (changed since install; remove the kit's \"hooks\" entries by hand)"
  fi
fi

echo ""
echo "Agentic Marketing Kit uninstall → $TARGET"
[ "$DRYRUN" = "1" ] && echo "  (dry run)"
echo ""
n=0
for rel in ${to_remove[@]+"${to_remove[@]}"}; do
  [ -e "$TARGET/$rel" ] || continue
  echo "  remove  $rel"; n=$((n + 1))
done
for rel in ${changed[@]+"${changed[@]}"}; do
  echo "  keep    $rel (not this version of the kit's file: yours, edited, or from another version; delete it by hand if you don't need it)"
done
[ -n "$SETTINGS_NOTE" ] && echo "$SETTINGS_NOTE"
[ -e "$SKILLS_MANIFEST" ] && echo "  keep    .agents/ and MARKETING_MAP.md (rerun with --skills-only to remove those skills)"
[ -d "$TARGET/.hook-state" ] && echo "  remove  .hook-state/"
[ "$n" = "0" ] && [ ! -d "$TARGET/.hook-state" ] && { echo "  nothing to remove"; exit 0; }

if [ "$DRYRUN" = "1" ]; then echo ""; echo "Dry run — nothing removed."; exit 0; fi
if [ "$FORCE" = "0" ]; then
  printf "\nProceed? [y/N] "; read -r ans || ans=n
  case "$ans" in y|Y|yes) ;; *) echo "Aborted."; exit 0 ;; esac
fi

for rel in ${to_remove[@]+"${to_remove[@]}"}; do rm -f "${TARGET:?}/$rel"; done
rm -rf "${TARGET:?}/.hook-state"
# Drop directories the kit created, but only once they are empty.
find "$TARGET/.claude" "$TARGET/agent_docs" -depth -type d -empty -delete 2>/dev/null || true
echo ""
echo "Removed."
