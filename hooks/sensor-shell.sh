#!/usr/bin/env bash
# sensor-shell.sh pre|post — PreToolUse/PostToolUse(Bash): attribute files a shell command wrote.
#
# sensor-edit.sh records what a session writes through Edit/Write. Writes through the shell
# (sed -i, a script, cp) went unrecorded, so the Stop gate either blamed the session for a
# neighbour's files or, after that was fixed, never saw the session's own shell writes.
# Before each command: the dirty files with their content hash. After it: the files whose
# hash moved go on the session's touched list, filtered so a neighbour's writes stay theirs:
#
#   - Where the command runs: the hook's repo, plus every repo it `cd`s into or names with
#     `git -C`. A command that only works in another repo writes nothing here, except the
#     files it names (27.11.2026: `cd ../control-bot && cargo fmt` left that repo unchecked
#     while the session was blamed for 32 wiki/inbox files in its own).
#   - A command that ran longer than SOLO_SHELL_ATTRIB_MAX_S (15 s) is credited only with
#     the files it names: over a 75-second `ssh … sleep` the neighbours wrote 32 files.
#   - A file another session recorded as its own during the command stays theirs.
# "Names" = the path, the file name, or its directory followed by `/` appears in the text.
# The cost: a long build that rewrites a file it does not name is not credited with it.
#
# Extra repos the session wrote in are listed in ${CLAUDE_CONFIG_DIR:-~/.claude}/solo/sensor-roots/<sid>
# so the Stop gate checks them too.

set -uo pipefail

INPUT=$(cat)
SID=$(printf '%s' "$INPUT" | jq -r '.session_id // empty' 2>/dev/null)
DIR=$(printf '%s' "$INPUT" | jq -r '.cwd // empty' 2>/dev/null)
CMD=$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null)
[[ -z "$SID" || -z "$DIR" || ! -d "$DIR" ]] && exit 0
KEY=${SID//[^A-Za-z0-9_-]/}
# A subagent's shell writes go to its own list, like sensor-edit.sh does for Edit/Write, so a
# running background agent's half-done files never block the parent's Stop gate;
# sensor-subagent-stop.sh hands the list over when the agent ends.
AID=$(printf '%s' "$INPUT" | jq -r '.agent_id // empty' 2>/dev/null)
if [[ -n "$AID" && -n "$KEY" ]]; then
  KEY="$KEY.agent-${AID//[^A-Za-z0-9_-]/}"
fi
MAX_S=${SOLO_SHELL_ATTRIB_MAX_S:-15}
ROOTS_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/solo/sensor-roots"
HOME_ROOT=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null)
# State lives with the first repo we can see; without one, under the config dir.
if [[ -n "$HOME_ROOT" ]]; then
  STATE="$(git -C "$HOME_ROOT" rev-parse --absolute-git-dir)/solo-sensor-shell"
else
  STATE="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/solo/sensor-shell"
fi
mkdir -p "$STATE" 2>/dev/null || exit 0
# One snapshot per tool call, not per session: subagents share the parent's session_id and run
# Bash in parallel, and one call's post read or removed another's snapshot (27.11.2026: 148
# inbox notes credited to one session, and a write lost). Without a tool_use_id: the session.
TID=$(printf '%s' "$INPUT" | jq -r '.tool_use_id // empty' 2>/dev/null)
TID=${TID//[^A-Za-z0-9_-]/}
SNAPS="$STATE/$KEY.d/${TID:-session}"

dirty() {  # $1 = repo root: "path blobhash" for every changed or untracked file, sorted
  # Content, not mtime: pre-commit stashes and restores unstaged files on every commit, which
  # rewrites their mtime with the same bytes, and the session was blamed for every neighbour's
  # dirty file (27.11.2026: 19 files on every Stop). A hash moves only when the bytes do.
  local root=$1 paths tmp
  paths=$({ git -C "$root" diff --name-only HEAD 2>/dev/null
            git -C "$root" ls-files -o --exclude-standard 2>/dev/null; } | sort -u)
  [[ -z "$paths" ]] && return 0
  # One git process for all files (a fork per file cost ~1 s on 200 dirty files); a deleted
  # path or a directory would break --stdin-paths, so those are marked "gone" up front.
  tmp=$(mktemp)
  (cd "$root" && printf '%s\n' "$paths" | while IFS= read -r p; do
     [[ -f "$p" ]] && printf '%s\n' "$p"; done) > "$tmp"
  { paste -d' ' "$tmp" <(cd "$root" && git hash-object --stdin-paths < "$tmp" 2>/dev/null)
    comm -23 <(printf '%s\n' "$paths") <(sort "$tmp") | sed 's/$/ gone/'; } | sort
  rm -f "$tmp"
}

targets() {  # repo roots the command cds into or names with git -C, one per line
  printf '%s\n' "$CMD" | grep -oE '(^|[;&|(]|&&|\|\|)[[:space:]]*cd[[:space:]]+[^;&|) ]+|git[[:space:]]+-C[[:space:]]+[^;&|) ]+' \
    | sed -E 's/.*(cd|-C)[[:space:]]+//; s/^["'\'']//; s/["'\'']$//' | while IFS= read -r d; do
      d=${d/#\~/$HOME}; d=${d//\$HOME/$HOME}
      [[ "$d" != /* ]] && d="$DIR/$d"
      git -C "$d" rev-parse --show-toplevel 2>/dev/null
    done | sort -u
}

named() {  # $1 = path relative to its repo: does the command text name it?
  local p=$1 base dir
  base=${p##*/}; dir=${p%/*}
  [[ "$CMD" == *"$p"* ]] && return 0
  [[ ${#base} -ge 4 && "$CMD" == *"$base"* ]] && return 0
  [[ "$dir" != "$p" && "$CMD" == *"$dir/"* ]] && return 0
  return 1
}

case "${1:-}" in
  pre)
    rm -rf "$SNAPS"; mkdir -p "$SNAPS" || exit 0
    find "$STATE/$KEY.d" -mindepth 1 -maxdepth 1 -type d -mmin +120 -exec rm -rf {} + 2>/dev/null   # calls that never got a post
    T=$(targets)
    # Where the command runs: its cd targets if it has any, else the hook's own repo.
    if [[ -n "$T" ]]; then RUNS=$T; else RUNS=$HOME_ROOT; fi
    { [[ -n "$HOME_ROOT" ]] && printf '%s\n' "$HOME_ROOT"; printf '%s\n' "$T"; } | grep -v '^$' | sort -u \
      | while IFS= read -r r; do
          runs=0; printf '%s\n' "$RUNS" | grep -qxF "$r" && runs=1
          n=$(printf '%s' "$r" | shasum | cut -c1-12)
          printf '%s %s\n' "$runs" "$r" >> "$SNAPS/repos"
          dirty "$r" > "$SNAPS/$n"
        done
    printf '%s' "$CMD" > "$SNAPS/cmd"
    ;;
  post)
    [[ -f "$SNAPS/repos" ]] || exit 0
    CMD=$(cat "$SNAPS/cmd" 2>/dev/null)
    START=$(stat -f %m "$SNAPS/cmd" 2>/dev/null || stat -c %Y "$SNAPS/cmd" 2>/dev/null || date +%s)
    LONG=0; (( $(date +%s) - START > MAX_S )) && LONG=1
    while read -r runs r; do
      n=$(printf '%s' "$r" | shasum | cut -c1-12)
      GD=$(git -C "$r" rev-parse --absolute-git-dir 2>/dev/null) || continue
      mkdir -p "$GD/solo-sensor-touched"
      REAL=$(cd "$r" && pwd -P)
      # what other sessions claimed while this command ran
      CLAIMED=$(find "$GD/solo-sensor-touched" -type f ! -name "$KEY" -newer "$SNAPS/cmd" -exec cat {} + 2>/dev/null)
      while IFS= read -r f; do
        [[ -z "$f" ]] && continue
        if [[ "$runs" == 1 && "$LONG" == 0 ]]; then
          printf '%s\n' "$CLAIMED" | grep -qxF "$REAL/$f" && ! named "$f" && continue
        else
          named "$f" || continue
        fi
        printf '%s/%s\n' "$REAL" "$f"
      done < <(comm -13 "$SNAPS/$n" <(dirty "$r") | sed -E 's/ [0-9a-f]{40,64}$//; s/ gone$//') \
        >> "$GD/solo-sensor-touched/$KEY"
      # an empty append still creates the list; only a repo with a credited file is an extra root
      [[ -s "$GD/solo-sensor-touched/$KEY" && "$r" != "$HOME_ROOT" ]] \
        && mkdir -p "$ROOTS_DIR" && { grep -qxF "$REAL" "$ROOTS_DIR/$KEY" 2>/dev/null || printf '%s\n' "$REAL" >> "$ROOTS_DIR/$KEY"; }
      [[ -s "$GD/solo-sensor-touched/$KEY" ]] || rm -f "$GD/solo-sensor-touched/$KEY"
      if [[ -n "$AID" && -s "$GD/solo-sensor-touched/$KEY" ]]; then
        IDX="${TMPDIR:-/tmp}/solo-sensor-agents"; mkdir -p "$IDX" 2>/dev/null &&
          printf '%s\n' "$GD/solo-sensor-touched/$KEY" >> "$IDX/${KEY/.agent-/.}"
      fi
    done < "$SNAPS/repos"
    rm -rf "$SNAPS"
    ;;
esac
exit 0
