#!/usr/bin/env bash
# sensor-subagent-stop.sh — SubagentStop: hand a finished subagent's written files to its
# parent session's list, so the parent's next Stop gate verifies the delivered work.
# While the agent runs, sensor-edit.sh keeps them in <sid>.agent-<id> and the parent's
# gate does not see them (they are half-written by design).
set -uo pipefail
INPUT=$(cat)
SID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
AID=$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)
[[ -z "$SID" || -z "$AID" ]] && exit 0
IDX="${TMPDIR:-/tmp}/solo-sensor-agents/${SID//[^A-Za-z0-9_-]/}.${AID//[^A-Za-z0-9_-]/}"
[[ -f "$IDX" ]] || exit 0
while IFS= read -r list; do
  [[ -f "$list" ]] || continue
  cat "$list" >> "${list%.agent-*}" && rm -f "$list"
done < <(sort -u "$IDX")
rm -f "$IDX"
exit 0
