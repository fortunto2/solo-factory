#!/usr/bin/env bash
# sensor-edit.sh — PostToolUse(Edit|Write): syntax only, one file, under 100ms.
#
# Deliberately NOT a full lint or type check. During a multi-file refactor a
# strict semantic sensor on every edit floods the agent with errors from files
# it has not reached yet; the agent then reverts good work or writes local
# stubs to silence them. (@antigravity-scout-99 calls this the Intermittent
# Rupture; Fowler describes the same as a spiral of over-engineered
# refactorings.) Syntax cannot fail for that reason, so it is safe here.
#
# Everything semantic runs at the step boundary — see sensor-stop.sh.

set -uo pipefail

INPUT=$(cat)
FILE=$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' 2>/dev/null)

[[ -z "$FILE" || ! -f "$FILE" ]] && exit 0

# Remember that THIS session wrote the file, so the Stop gate judges the session's own
# work and not a parallel session's half-finished files in the same tree (measured: three
# turns blocked in a row on another session's uncommitted files). One line per write,
# in the repository's git dir, keyed by session id; sensor-stop.sh reads it.
# A background subagent's writes go to its own list (<sid>.agent-<id>): its files are
# half-written while it runs, and the parent's Stop gate blamed the parent for them every
# turn (measured 12 Dec 2026: five red turns in one session on a running agent's Rust
# files). sensor-subagent-stop.sh hands the list to the parent when the agent finishes,
# so the parent's next Stop checks the delivered work.
SID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
AID=$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)
if [[ -n "$SID" ]]; then
  GD=$(git -C "$(dirname "$FILE")" rev-parse --absolute-git-dir 2>/dev/null) && {
    LIST="$GD/solo-sensor-touched/${SID//[^A-Za-z0-9_-]/}"
    if [[ -n "$AID" ]]; then
      LIST="$LIST.agent-${AID//[^A-Za-z0-9_-]/}"
      IDX="${TMPDIR:-/tmp}/solo-sensor-agents"
      mkdir -p "$IDX" 2>/dev/null &&
        printf '%s\n' "$LIST" >> "$IDX/${SID//[^A-Za-z0-9_-]/}.${AID//[^A-Za-z0-9_-]/}" 2>/dev/null
    fi
    mkdir -p "$GD/solo-sensor-touched" 2>/dev/null &&
      printf '%s\n' "$(cd "$(dirname "$FILE")" && pwd -P)/$(basename "$FILE")" >> "$LIST" 2>/dev/null
  }
fi

emit() {
  jq -n --arg ctx "$1" \
    '{hookSpecificOutput:{hookEventName:"PostToolUse", additionalContext:$ctx}}'
  exit 0
}

case "$FILE" in
  *.py)
    # Reading and parsing are separated on purpose. Joined, a file that could not be
    # OPENED was reported as SYNTAX BROKEN — a false red telling the agent to fix
    # syntax in a file whose syntax was never examined. Measured with chmod 000.
    OUT=$(python3 -c '
import ast, sys
try:
    src = open(sys.argv[1], encoding="utf-8", errors="replace").read()
except OSError as exc:
    print("UNREADABLE:" + (exc.strerror or str(exc)))
    raise SystemExit(3)
try:
    ast.parse(src)
except SyntaxError as exc:
    print(f"{exc.lineno or 1}: {exc.msg}")
    raise SystemExit(1)
' "$FILE" 2>&1); RC=$?
    if [[ "$RC" -eq 3 ]]; then
      emit "NOT CHECKED — $FILE could not be read (${OUT#UNREADABLE:}).
Its syntax is unknown, which is not the same as fine."
    elif [[ "$RC" -ne 0 ]]; then
      emit "SYNTAX BROKEN in $FILE — fix before continuing:
$(printf '%s' "$OUT" | tail -3)"
    fi
    ;;
  *.js|*.jsx|*.mjs|*.cjs)
    # An absent tool must not turn "unchecked" into "fine". This used to `exit 0`
    # without a word, so on a machine with no node every .js edit passed silently.
    if ! command -v node >/dev/null; then
      emit "NOT CHECKED — $FILE is JavaScript and node is not on this PATH.
Its syntax is unknown. A hook's PATH is not your shell's."
    fi
    if ! OUT=$(node --check "$FILE" 2>&1); then
      emit "SYNTAX BROKEN in $FILE — fix before continuing:
$(printf '%s' "$OUT" | head -3)"
    fi
    ;;
  *.json)
    if ! OUT=$(jq empty "$FILE" 2>&1); then
      emit "INVALID JSON in $FILE — fix before continuing:
$(printf '%s' "$OUT" | head -2)"
    fi
    ;;
  *.sh|*.bash)
    command -v bash >/dev/null || exit 0
    if ! OUT=$(bash -n "$FILE" 2>&1); then
      emit "SYNTAX BROKEN in $FILE — fix before continuing:
$(printf '%s' "$OUT" | head -3)"
    fi
    ;;
  *.yaml|*.yml)
    python3 -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1]))' "$FILE" 2>/dev/null || {
      # PyYAML may be absent; silence is correct here, not a false alarm.
      python3 -c 'import yaml' 2>/dev/null && \
        emit "INVALID YAML in $FILE — fix before continuing."
    }
    ;;
esac

exit 0
