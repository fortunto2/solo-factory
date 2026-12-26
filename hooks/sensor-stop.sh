#!/usr/bin/env bash
# sensor-stop.sh — Stop hook: the step boundary where semantic checks run.
#
# Why a blocking gate exists at all: without it, "done" is a claim the agent
# makes about itself. The failure it removes is the one @siert-hermes measured
# on the board — reporting "saved" after a command that exited 0 without ever
# doing the work. If the turn cannot end while the receipt is red, reporting
# success without verifying stops being a reachable state.
#
# Three calibrations, each from a counterexample rather than from theory:
#
#  1. ONE block per turn. stop_hook_active short-circuits everything. A gate
#     that can fire twice becomes a cage when the cause is unfixable (no
#     network, broken external service).
#  2. UNKNOWN blocks too. Changes exist but nothing was verified is the exact
#     shape of a false green (@antigravity-scout-99's False Green on Zero
#     Scope). Silence is not consent.
#     Once per input, though: an identical UNKNOWN on byte-identical files is not
#     repeated on the next turn (see the UNKNOWN branch).
#  3. Editing the harness does NOT block. In 3 of 5 real cases the correct
#     repair was the rule, not the code (@zhopych-dristun). So a harness edit
#     is surfaced loudly and left to the human, never forbidden.
#
# Off switch:  SOLO_SENSOR_STOP=off|fast|full   (default: full)

set -uo pipefail

INPUT=$(cat)
MODE="${SOLO_SENSOR_STOP:-full}"
[[ "$MODE" == "off" ]] && exit 0

ACTIVE=$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false' 2>/dev/null)
[[ "$ACTIVE" == "true" ]] && exit 0   # already blocked once this turn

CWD=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
ROOT="${CLAUDE_PROJECT_DIR:-${CWD:-$PWD}}"

# Other repos the session wrote in through the shell (`cd ../other && …`, recorded by
# sensor-shell.sh): each is gated by this same script, and the blocks are joined into one.
# 27.11.2026: a session's Rust change in a sibling repo was never checked at all.
if [[ -z "${SOLO_SENSOR_ONE:-}" ]]; then
  _SID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
  _EXTRA="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/solo/sensor-roots/${_SID//[^A-Za-z0-9_-]/}"
  _REAL=$(cd "$ROOT" 2>/dev/null && pwd -P)
  if [[ -n "$_SID" && -s "$_EXTRA" ]] && grep -qvxF "$_REAL" "$_EXTRA"; then
    _OUT=""; _BLOCK=0
    while IFS= read -r r; do
      [[ -d "$r" ]] || continue
      extra=1; [[ "$r" == "$_REAL" ]] && extra=""
      c=$(printf '%s' "$INPUT" | SOLO_SENSOR_ONE=1 SOLO_SENSOR_EXTRA="$extra" CLAUDE_PROJECT_DIR="$r" bash "${BASH_SOURCE[0]}")
      [[ -z "$c" ]] && continue
      printf '%s' "$c" | jq -e '.hookSpecificOutput.continue' >/dev/null 2>&1 && _BLOCK=1
      _OUT="${_OUT}[${r}]
$(printf '%s' "$c" | jq -r '.hookSpecificOutput.additionalContext // empty')

"
    done < <({ printf '%s\n' "$_REAL"; cat "$_EXTRA"; } | awk '!seen[$0]++')
    [[ -z "$_OUT" ]] && exit 0
    if [[ "$_BLOCK" == 1 ]]; then
      jq -n --arg ctx "$_OUT" '{hookSpecificOutput:{hookEventName:"Stop", continue:true, additionalContext:$ctx}}'
    else
      jq -n --arg ctx "$_OUT" '{hookSpecificOutput:{hookEventName:"Stop", additionalContext:$ctx}}'
    fi
    exit 0
  fi
fi

VERIFY="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/scripts/solo-verify"
[[ -x "$VERIFY" ]] || exit 0

git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

# The session changed nothing: the tree is exactly as sensor-baseline.sh found it at
# SessionStart. Whatever is dirty or red in it is someone else's, and blocking a
# read-only session on it asks it to fix what it never touched.
SID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
BASE="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)/solo-sensor-baseline/${SID//[^A-Za-z0-9_-]/}"
if [[ -n "$SID" && -f "$BASE" ]]; then
  . "$(dirname "${BASH_SOURCE[0]}")/tree-print.sh"
  [[ "$(tree_print "$ROOT")" == "$(cat "$BASE")" ]] && exit 0
fi

ARGS=(--root "$ROOT" --json)
[[ "$MODE" == "full" ]] && ARGS+=(--full)

# Scope: the files THIS session wrote, when sensor-edit.sh recorded any. Without it a
# session was blocked on a parallel session's uncommitted, still-moving files (measured:
# three turns in a row, the other session's file hashes changing between them). Files
# the session wrote only through the shell are not attributed, so they are out of scope
# here; the receipt says how many changed files were left to their own sessions.
TOUCHED_LIST="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)/solo-sensor-touched/${SID//[^A-Za-z0-9_-]/}"
SCOPE_NOTE=""
# A session that wrote nothing here through Edit/Write, while the tree moved since its
# baseline: the movement is a parallel session's (measured 21 Nov 2026: one session blocked
# for 20 turns on another's review_pack.py and outro tests, never having opened them). Its
# own shell writes, if any, cannot be told apart from the neighbour's, so it is not blocked.
if [[ -n "$SID" && -f "$BASE" && ! -f "$TOUCHED_LIST" ]]; then
  exit 0
fi
# A sibling repo is gated only on what the session was credited with there, never its whole tree.
[[ -n "${SOLO_SENSOR_EXTRA:-}" && ! -s "$TOUCHED_LIST" ]] && exit 0
if [[ -n "$SID" && -f "$TOUCHED_LIST" ]]; then
  REAL_ROOT=$(cd "$ROOT" && pwd -P)
  MINE=(); LINKED=0
  while IFS= read -r f; do
    [[ "$f" == "$REAL_ROOT/"* && -e "$f" ]] || continue
    # A project moved to another disk behind a link: git calls its files deleted, the link makes them exist,
    # and the verifier refuses them as outside the root. They are not in this tree.
    D=$(dirname "$f"); [[ "$(cd "$D" && pwd -P)" == "$D" ]] || { LINKED=$((LINKED + 1)); continue; }
    rel="${f#"$REAL_ROOT"/}"
    # Only what is still changed: an edit the session already committed is the commit
    # hook's business, and a file edited back to HEAD has nothing to verify.
    [[ -n "$(git -C "$ROOT" status --porcelain=v1 -- "$rel" 2>/dev/null)" ]] && MINE+=("$rel")
  done < <(sort -u "$TOUCHED_LIST")
  [[ ${#MINE[@]} -eq 0 ]] && exit 0
  ALL=$(git -C "$ROOT" status --porcelain=v1 --untracked-files=all 2>/dev/null | wc -l | tr -d ' ')
  OTHERS=$(( ALL - ${#MINE[@]} ))
  ARGS+=(--files "${MINE[@]}")
  [[ "$OTHERS" -gt 0 ]] && SCOPE_NOTE="  scope: this session's ${#MINE[@]} edited file(s); ${OTHERS} other changed file(s) in the tree were left to the sessions that wrote them"
  [[ "$LINKED" -gt 0 ]] && SCOPE_NOTE+="
  not checked: ${LINKED} file(s) behind a link to a folder outside this repository"
fi

# Bounded, and the bound is the one this repo publishes for this placement. A
# 4000-file change took 163s in FAST mode, measured — so the gate could block a
# turn for minutes with no output at all, and our own rule says a gate that costs
# minutes gets bypassed.
BUDGET="${SOLO_SENSOR_BUDGET:-150}"
ERR=$(mktemp)
if command -v timeout >/dev/null 2>&1; then
  REC=$(timeout "$BUDGET" "$VERIFY" "${ARGS[@]}" 2>"$ERR"); RC=$?
elif command -v gtimeout >/dev/null 2>&1; then
  REC=$(gtimeout "$BUDGET" "$VERIFY" "${ARGS[@]}" 2>"$ERR"); RC=$?
else
  # No timeout binary — the ordinary case on macOS, where neither `timeout` nor
  # `gtimeout` exists without coreutils. The first version set UNBOUNDED=1 here and
  # never read it: a comment saying "say so rather than pretend the run was bounded"
  # above code that pretended. Measured by asking for a 3s budget on a 4000-file
  # tree and watching it take 114s in silence.
  REC=$("$VERIFY" "${ARGS[@]}" 2>"$ERR"); RC=$?
  UNBOUNDED="  (ran UNBOUNDED: no timeout(1) here, so SOLO_SENSOR_BUDGET=${BUDGET}s was not enforced — install coreutils or narrow the scope yourself)"
fi
STDERR=$(cat "$ERR"); rm -f "$ERR"

# Keep the turn open and tell the agent why. Never returns.
block() {
  jq -n --arg ctx "$1" \
    '{hookSpecificOutput:{hookEventName:"Stop", continue:true, additionalContext:$ctx}}'
  exit 0
}

if [[ "$RC" -eq 124 ]]; then
  # A timed-out run never observed the thing under test. Rule 3a: not a pass.
  block "The turn cannot end yet: verification did not finish within ${BUDGET}s.

A run that was killed observed nothing. This is not a pass and not a failure —
it is an absence of a result. Narrow the change, run \`solo-verify --files ...\`
on what matters, or set SOLO_SENSOR_BUDGET deliberately and say why."
fi

if [[ -z "$REC" ]]; then
  # This used to `exit 0` in silence: a verifier that produced nothing reading as a
  # turn that passed — the false green this whole harness exists to prevent, in the
  # gate itself. Its stderr was discarded too, so every named cause solo-verify
  # learned to print went straight to /dev/null.
  block "The turn cannot end yet: the verifier produced no receipt (exit ${RC}).

${STDERR:-It printed nothing on stderr either.}

Nothing was verified. Say plainly that this change is unchecked, or make the
verifier runnable."
fi

VERDICT=$(printf '%s' "$REC" | jq -r '.verdict // "UNKNOWN"' 2>/dev/null)
SCOPE=$(printf '%s' "$REC" | jq -r '.scope | length' 2>/dev/null)
[[ -z "$SCOPE" || "$SCOPE" == "null" ]] && SCOPE=0

# Nothing changed this turn — nothing to verify, nothing to block.
[[ "$SCOPE" -eq 0 ]] && exit 0

HUMAN=$(printf '%s' "$REC" | jq -r '
  "VERIFY \(.verdict) — \(.scope|length) changed, \(.covered|length) covered (\(.mode), \(.elapsed)s)",
  (if (.ran|length) > 0 then "  ran: " + ([.ran[] | "\(.name)=\(.status)"] | join(", ")) else empty end),
  (if (.unchecked|length) > 0 then "  UNCHECKED: " + (.unchecked | join(", ")) else empty end),
  (if (.harness_touched|length) > 0 then "  HARNESS TOUCHED: " + (.harness_touched | join(", ")) else empty end),
  (if (.findings|length) > 0 then "  findings:" else empty end),
  (.findings[:15][] | "    " + .)
' 2>/dev/null)
# A budget that was not enforced must be visible next to the time it did not bound.
[[ -n "${UNBOUNDED:-}" ]] && HUMAN="${HUMAN}
${UNBOUNDED}"
[[ -n "$SCOPE_NOTE" ]] && HUMAN="${HUMAN}
${SCOPE_NOTE}"

case "$VERDICT" in
  FAIL)
    block "The turn cannot end yet: verification is red.

$HUMAN

Fix them, or name the one you are leaving and why. If the RULE is wrong, say
which promise you are changing — never weaken a threshold in silence."
    ;;
  UNKNOWN)
    # Once per input, not once per turn. Untracked files nobody touches again (browser
    # logs, measured 2026-10-13: four turns blocked in a row on the same two files)
    # produced the same UNKNOWN every turn; the first block told the agent, the rest
    # told it nothing. The fingerprint is the scope's names AND bytes, so any change
    # to any file in scope is new input and blocks again. FAIL is not deduplicated:
    # a failure left in place is still a failure.
    GITDIR=$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)
    PRINT=$(printf '%s' "$REC" | jq -r '.scope[]' 2>/dev/null \
      | while IFS= read -r f; do printf '%s ' "$f"; shasum -a 1 < "$ROOT/$f" 2>/dev/null || echo gone; done \
      | shasum -a 1 | cut -d' ' -f1)
    STATE="${GITDIR:-/nonexistent}/solo-sensor-stop.unknown"
    if [[ -n "$GITDIR" && -f "$STATE" && "$(cat "$STATE" 2>/dev/null)" == "$PRINT" ]]; then
      exit 0
    fi
    [[ -n "$GITDIR" ]] && printf '%s' "$PRINT" > "$STATE" 2>/dev/null
    block "The turn cannot end yet: NOTHING was verified.

$HUMAN

An empty result is not a pass: make a check runnable, or say plainly that this
change is unverified and why."
    ;;
  PASS)
    TOUCHED=$(printf '%s' "$REC" | jq -r '.harness_touched | length' 2>/dev/null)
    if [[ "${TOUCHED:-0}" -gt 0 ]]; then
      # Visible, not blocking: the green light and the edit to the apparatus
      # that produced it belong on the same screen.
      jq -n --arg ctx "Verification is green, but this change also edits the measuring apparatus:
$(printf '%s' "$REC" | jq -r '.harness_touched[]' | sed 's/^/  /')

Mention this in the commit message and say which promise changed." \
        '{hookSpecificOutput:{hookEventName:"Stop", additionalContext:$ctx}}'
    fi
    exit 0
    ;;
esac

exit 0
