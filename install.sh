#!/usr/bin/env bash
#
# install.sh — Agentic Marketing Kit installer
#
# Copies the kit into a product repo. Run from inside a kit checkout:
#
#   bash install.sh [TARGET_DIR] [flags]
#
# Flags:
#   --upgrade     Update kit-managed files; never overwrite your overlay
#                 (CLAUDE.project.md, MARKETING_MAP.md, linear.md)
#   --gitignore   Add kit files to the target's .gitignore (keep the kit local)
#   --dry-run     Print what would happen; change nothing
#   --force       Replace existing kit-managed files (the overlay is never
#                 overwritten; .claude/settings.json is merged, not replaced)
#                 Neither flag touches a CLAUDE.md that isn't the kit's. Any
#                 other file that differs is saved to .kit-backup/ first.
#   --skills-only Install only the skills, under .agents/, for agents other than
#                 Claude Code. No hooks, no CLAUDE.md; works next to other kits.
#                 Takes --upgrade and --dry-run. See skills-only/skills_only.py
#
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
TARGET="$PWD"
UPGRADE=0; GITIGNORE=0; DRYRUN=0; FORCE=0; SKILLS_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --upgrade) UPGRADE=1; shift ;;
    --gitignore) GITIGNORE=1; shift ;;
    --dry-run) DRYRUN=1; shift ;;
    --force) FORCE=1; shift ;;
    --skills-only) SKILLS_ONLY=1; shift ;;
    -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "Unknown flag: $1" >&2; exit 2 ;;
    *) TARGET="$1"; shift ;;
  esac
done

TARGET="$(cd "$TARGET" 2>/dev/null && pwd || echo "$TARGET")"
if [ "$SRC" = "$TARGET" ]; then
  echo "install: refusing to install the kit into itself ($SRC)." >&2
  echo "Run this from your product repo, pointing at a kit checkout:" >&2
  echo "  bash /path/to/agentic-marketing-kit/install.sh \"\$PWD\"" >&2
  exit 2
fi

# Skills only: its own paths and manifest, so another kit here is no conflict.
if [ "$SKILLS_ONLY" = "1" ]; then
  if [ "$FORCE" = "1" ] || [ "$GITIGNORE" = "1" ]; then
    echo "install: --skills-only takes --upgrade and --dry-run only. It never replaces a file you changed." >&2
    exit 2
  fi
  command -v python3 >/dev/null 2>&1 || { echo "install: --skills-only needs python3." >&2; exit 2; }
  args=(install "$SRC" "$TARGET")
  [ "$UPGRADE" = "1" ] && args+=(--upgrade)
  [ "$DRYRUN" = "1" ] && args+=(--dry-run)
  exec python3 "$SRC/skills-only/skills_only.py" "${args[@]}"
fi

# Another Claude kit here uses the same CLAUDE.md and hook names. The map alone
# isn't enough to refuse: a repo can have its own DESIGN_MAP.md and no kit. So
# each kit is two files only it ships; session-start.sh won't do, because this
# kit installs one too. The Code Kit's minimal profile has no CODEBASE_MAP.md,
# so that kit is two of its hooks.
for pair in DESIGN_MAP.md:.claude/hooks/motion-gate.sh .claude/hooks/secret-scan.sh:.claude/hooks/commit-gate.sh MANUSCRIPT_MAP.md:.claude/hooks/citation-gate.sh; do
  mark="${pair%%:*}"; hook="${pair#*:}"
  [ -e "$TARGET/$mark" ] && [ -e "$TARGET/$hook" ] || continue
  echo "install: this folder already has another Claude kit ($mark and $hook). Nothing was changed." >&2
  echo "Both kits use CLAUDE.md and the same hook names, so one kit's rules and checks would replace the other's, with or without --force." >&2
  echo "Install into a subfolder, and open Claude Code in that subfolder:" >&2
  echo "  bash \"$SRC/install.sh\" \"$TARGET/marketing\"" >&2
  exit 2
done

say() { printf '%s\n' "$1"; }

# The installer keeps no record of what it wrote, so a file that differs from the
# kit's copy may be an older version or the user's own work. backup FROM REL saves
# it to this run's .kit-backup/<UTC time>/, which ignores itself in git.
BACKUP_DIR=""
backup() {
  if [ -z "$BACKUP_DIR" ]; then
    local stamp n=1
    stamp=".kit-backup/$(date -u +%Y%m%dT%H%M%SZ)"
    BACKUP_DIR="$stamp"
    while [ -e "$TARGET/$BACKUP_DIR" ]; do n=$((n + 1)); BACKUP_DIR="$stamp-$n"; done
    mkdir -p "$TARGET/$BACKUP_DIR"
    [ -e "$TARGET/.kit-backup/.gitignore" ] || printf '*\n' > "$TARGET/.kit-backup/.gitignore"
  fi
  mkdir -p "$(dirname "$TARGET/$BACKUP_DIR/$2")"
  cp -p "$1" "$TARGET/$BACKUP_DIR/$2"
}

# Every version of the kit's CLAUDE.md has this heading; no other kit's does.
kit_claude_md() { grep -qx '## Cardinal Rule: True and Specific' "$1" 2>/dev/null; }

do_cp() {  # do_cp SRC_REL [overlay]  (file or dir); overlay files are never replaced; honors --dry-run
  local rel="$1" overlay="${2:-0}"
  local from="$SRC/$rel" to="$TARGET/$rel"
  [ -e "$from" ] || return 0
  if [ -d "$from" ]; then  # per file, so a user's own files in the same folder don't block the kit's
    local f
    while IFS= read -r f; do do_cp "${f#"$SRC"/}" "$overlay"; done < <(find "$from" -type f | sort)
    return 0
  fi
  if [ "$overlay" = "1" ] && [ -e "$to" ]; then
    say "  skip (overlay, kept)   $rel"; return 0
  fi
  if [ "$rel" = "CLAUDE.md" ] && [ -e "$to" ] && ! kit_claude_md "$to"; then
    say "  skip (yours, kept)     $rel"; return 0
  fi
  if [ -e "$to" ] && [ "$FORCE" = "0" ] && [ "$UPGRADE" = "0" ]; then
    say "  exists (use --force / --upgrade to replace)  $rel"; return 0
  fi
  local differs=0
  if [ -e "$to" ] && ! cmp -s "$from" "$to"; then differs=1; fi
  if [ "$DRYRUN" = "1" ]; then
    if [ "$differs" = "1" ]; then say "  would replace, saving the old one to .kit-backup/  $rel"; else say "  would copy  $rel"; fi
    return 0
  fi
  if [ "$differs" = "1" ]; then backup "$to" "$rel"; fi
  mkdir -p "$(dirname "$to")"
  cp "$from" "$to"
  if [ "$differs" = "1" ]; then say "  replaced  $rel (old one: $BACKUP_DIR/$rel)"; else say "  copied  $rel"; fi
}

say ""
say "Agentic Marketing Kit → $TARGET"
say "  source: $SRC"
[ "$DRYRUN" = "1" ] && say "  (dry run — no changes)"
say ""

# Kit-managed (updated by --upgrade)
do_cp "CLAUDE.md"
do_cp ".claude/agents"
do_cp ".claude/hooks"
do_cp ".claude/skills"
do_cp "agent_docs"

# .claude/settings.json: merge the kit's hooks into an existing file instead of
# skipping it (hooks never wired) or replacing it (user permissions lost).
SETTINGS=".claude/settings.json"
if [ ! -e "$TARGET/$SETTINGS" ]; then
  do_cp "$SETTINGS"
elif [ "$DRYRUN" = "1" ]; then
  say "  would merge kit hooks into  $SETTINGS"
elif command -v python3 >/dev/null 2>&1; then
  SETTINGS_BEFORE="$(mktemp)"
  trap 'rm -f "$SETTINGS_BEFORE"' EXIT
  cp -p "$TARGET/$SETTINGS" "$SETTINGS_BEFORE"
  if python3 - "$SRC/$SETTINGS" "$TARGET/$SETTINGS" <<'PY'
import json, sys
kit = json.load(open(sys.argv[1]))
path = sys.argv[2]
user = json.load(open(path))
before = json.dumps(user, sort_keys=True)
hooks = user.setdefault("hooks", {})
for event, groups in kit.get("hooks", {}).items():
    have = {h.get("command") for g in hooks.get(event, []) for h in g.get("hooks", [])}
    for g in groups:
        new = [h for h in g.get("hooks", []) if h.get("command") not in have]
        if new:
            hooks.setdefault(event, []).append(dict(g, hooks=new))
if json.dumps(user, sort_keys=True) != before:
    with open(path, "w") as f:
        json.dump(user, f, indent=2)
        f.write("\n")
PY
  then
    if cmp -s "$SETTINGS_BEFORE" "$TARGET/$SETTINGS"; then say "  kit hooks already in  $SETTINGS"
    else backup "$SETTINGS_BEFORE" "$SETTINGS"; say "  merged kit hooks into  $SETTINGS (old one: $BACKUP_DIR/$SETTINGS)"
    fi
  else say "  WARNING: could not parse $SETTINGS; add the \"hooks\" block from $SRC/$SETTINGS by hand"
  fi
else
  say "  WARNING: $SETTINGS exists and python3 is missing; add the \"hooks\" block from $SRC/$SETTINGS by hand"
fi

# CLAUDE.md that isn't the kit's means the kit's rules never load.
if [ -e "$TARGET/CLAUDE.md" ] && ! kit_claude_md "$TARGET/CLAUDE.md"; then
  say "  WARNING: your own CLAUDE.md was kept, so the kit's rules will not load."
  say "           To use them, move your CLAUDE.md to CLAUDE.project.md, then rerun this."
fi

# Project overlay (never overwritten once it exists)
do_cp "CLAUDE.project.md" 1
do_cp "MARKETING_MAP.md" 1

# linear.md: the kit's own task list stays in the kit; the target gets an empty one.
if [ ! -e "$TARGET/linear.md" ]; then
  if [ "$DRYRUN" = "1" ]; then
    say "  would create  linear.md"
  else
    cp "$SRC/templates/linear.md" "$TARGET/linear.md"
    say "  created  linear.md"
  fi
else
  say "  skip (overlay, kept)   linear.md"
fi

# Hooks must stay executable
if [ "$DRYRUN" = "0" ] && [ -d "$TARGET/.claude/hooks" ]; then
  chmod +x "$TARGET"/.claude/hooks/*.sh 2>/dev/null || true
fi

if [ "$GITIGNORE" = "1" ] && [ "$DRYRUN" = "0" ]; then
  GI="$TARGET/.gitignore"
  for line in "CLAUDE.md" ".claude/" "agent_docs/" "MARKETING_MAP.md" "CLAUDE.project.md" "linear.md"; do
    grep -qxF "$line" "$GI" 2>/dev/null || echo "$line" >> "$GI"
  done
  # Always ignore transient state
  for line in ".hook-state/" "reports/"; do
    grep -qxF "$line" "$GI" 2>/dev/null || echo "$line" >> "$GI"
  done
  say "  updated .gitignore"
fi

say ""
[ -n "$BACKUP_DIR" ] && { say "The files this run replaced are in $BACKUP_DIR/. Check them for your own edits."; say ""; }
say "Done. Next steps:"
say "  1. Start a Claude Code session; session-start.sh reports the marketing map state."
say "  2. Fill in MARKETING_MAP.md: product, audience, positioning, voice, evidence, channels."
say "  3. Ask for copy in plain words; nothing is published without your approval."
say ""
