#!/usr/bin/env bats
# irreversible_guard.py — an irreversible or outward command needs a human, decided from
# the command itself, never from state the agent can change.

G="${BATS_TEST_DIRNAME}/../hooks/irreversible_guard.py"

setup() {
  export SOLO_GUARD_LOG="$BATS_TEST_TMPDIR/guard.log"
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME/.claude"
  export CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/proj"; mkdir -p "$CLAUDE_PROJECT_DIR/.claude"
  unset SOLO_ALLOW_DESTRUCTIVE
  GUARD_WS=""
}

teardown() {
  [ -z "$GUARD_WS" ] || python3 -c 'import shutil,sys; shutil.rmtree(sys.argv[1], ignore_errors=True)' "$GUARD_WS"
}

run_guard() {  # command, [mode] -> decision word or "none"
  python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","permission_mode":sys.argv[2],"tool_input":{"command":sys.argv[1]}}))' "$1" "${2:-default}" \
    | python3 "$G" | python3 -c 'import json,sys; d=sys.stdin.read().strip(); print(json.loads(d)["hookSpecificOutput"]["permissionDecision"] if d else "none")'
}

@test "the table: dangerous commands are asked about, ordinary ones pass silently" {
  while IFS='|' read -r cmd want; do
    got=$(run_guard "$cmd")
    [ "$got" = "$want" ] || { echo "'$cmd': want $want, got $got"; return 1; }
  done <<'TABLE'
git push --force origin main|ask
git push -f|ask
git push --force-with-lease origin feat|ask
git push origin +main|ask
git -C repo push --delete origin old-branch|ask
git push origin :old-branch|ask
cd repo && git push origin --delete a b|ask
cd 'app' && git push --force|ask
cd 'app' && git push|none
rm -rf /srv/data/project|ask
rm -r src|ask
gh repo delete owner/name --yes|ask
gh release delete v1.0|ask
git push|none
git push origin main|none
git push -u origin feature|none
git branch -d local-branch|none
git push --dry-run origin main|none
rm -rf /tmp/build-123|none
rm -rf $TMPDIR/x|none
rm -rf node_modules target dist|none
rm file.txt|none
rm -f a.log|none
echo "git push --force is dangerous"|none
rtk git push --force origin main|ask
rtk bypass rm -rf /srv/data|ask
rtk sudo rm -rf /srv/x|ask
sudo rtk git push -f|ask
/opt/homebrew/bin/rtk git push --force origin main|ask
rtk git push origin main|none
rtk git status|none
TABLE
}

@test "bypassPermissions and dontAsk get a deny with a reason, because no prompt is guaranteed there" {
  [ "$(run_guard 'git push --force' bypassPermissions)" = deny ]
  [ "$(run_guard 'git push --force' dontAsk)" = deny ]
  [ "$(run_guard 'git push --force' auto)" = deny ]
}

@test "an inline VAR=1 prefix does not reach the guard; only the session environment does" {
  [ "$(run_guard 'SOLO_ALLOW_DESTRUCTIVE=1 git push --force' bypassPermissions)" = deny ]
  out=$(SOLO_ALLOW_DESTRUCTIVE=1 run_guard 'git push --force' bypassPermissions)
  [ "$out" = none ]
}

@test "a project pattern file adds project-specific deletes" {
  printf '# videos\nyt_upload\\.py\\s+delete\n' > "$CLAUDE_PROJECT_DIR/.claude/irreversible-commands.txt"
  [ "$(run_guard 'uv run scripts/yt_upload.py delete ABC --yes')" = ask ]
  [ "$(run_guard 'uv run scripts/yt_upload.py list')" = none ]
}

@test "every match is logged once as a JSON line; a pass is not logged" {
  run_guard 'git push --force' >/dev/null
  run_guard 'git push' >/dev/null
  [ "$(wc -l < "$SOLO_GUARD_LOG" | tr -d ' ')" = 1 ]
  python3 -c 'import json,sys; e=json.loads(open(sys.argv[1]).readline()); assert e["rule"]=="force-push" and e["decision"]=="ask"' "$SOLO_GUARD_LOG"
}

@test "other tools and broken input produce no output" {
  out=$(printf '{"tool_name":"Edit","tool_input":{"command":"git push --force"}}' | python3 "$G"); [ -z "$out" ]
  out=$(printf 'not json' | python3 "$G"); [ -z "$out" ]
}

run_guard_cwd() {  # command, cwd -> decision word or "none" (bypassPermissions)
  python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","permission_mode":"bypassPermissions","cwd":sys.argv[2],"tool_input":{"command":sys.argv[1]}}))' "$1" "$2" \
    | python3 "$G" | python3 -c 'import json,sys; d=sys.stdin.read().strip(); print(json.loads(d)["hookSpecificOutput"]["permissionDecision"] if d else "none")'
}

@test "a project's _work dir is throwaway: rm -r inside it passes, climbing out or a symlink out does not" {
  # Outside tmp on purpose: anything under /var/folders or /tmp passes as tmp already.
  W=$(mktemp -d "$BATS_TEST_DIRNAME/.guard-ws.XXXXXX"); GUARD_WS=$W; mkdir -p "$W/proj/_work/clone" "$W/docs"
  ln -s "$W/docs" "$W/proj/_work/link"
  [ "$(run_guard_cwd "rm -rf $W/proj/_work/clone" /)" = none ]
  [ "$(run_guard_cwd "rm -rf _work/clone" "$W/proj")" = none ]
  [ "$(run_guard_cwd "rm -rf clone" "$W/proj/_work")" = none ]
  [ "$(run_guard_cwd "rm -rf $W/proj/_work" /)" = none ]
  [ "$(run_guard_cwd "rm -rf $W/proj/_work/../src" /)" = deny ]
  [ "$(run_guard_cwd "rm -rf $W/proj/_work/link/" /)" = deny ]
  [ "$(run_guard_cwd "rm -rf $W/docs" /)" = deny ]
  [ "$(run_guard_cwd "rm -rf $W/proj/_work/clone $W/docs" /)" = deny ]
  [ "$(run_guard_cwd "rm -rf src" "$W/proj")" = deny ]
}

@test "a checkout under _work (a worktree) is not throwaway for a session working inside it" {
  W=$(mktemp -d "$BATS_TEST_DIRNAME/.guard-ws.XXXXXX"); GUARD_WS=$W; mkdir -p "$W/proj/_work/wt-a/src" "$W/proj/_work/wt-a/_work/tmp"
  [ "$(run_guard_cwd "rm -rf src" "$W/proj/_work/wt-a")" = deny ]
  [ "$(run_guard_cwd "rm -rf $W/proj/_work/wt-a/src" "$W/proj/_work/wt-a/src")" = deny ]
  [ "$(run_guard_cwd "rm -rf _work/tmp" "$W/proj/_work/wt-a")" = none ]
  [ "$(run_guard_cwd "rm -rf _work/wt-a" "$W/proj")" = none ]
}

@test "cd DIR && rm -r: the path is judged in DIR; an unknown cd never makes a relative path throwaway" {
  [ "$(run_guard 'cd /private/tmp/claude-501/s/1/scratchpad && rm -rf op && git clone x op')" = none ]
  [ "$(run_guard 'cd /tmp/w && rm -rf build')" = none ]
  [ "$(run_guard 'cd /tmp/w; rm -rf data')" = ask ]
  [ "$(run_guard 'cd $X && rm -rf data')" = ask ]
  [ "$(run_guard 'cd /tmp/w && cd /Users/x/repo && rm -rf src')" = ask ]
  [ "$(run_guard 'cd /tmp/w && rm -rf /Users/x/repo')" = ask ]
}

@test "auto mode: every rule is denied with a move that needs no human" {
  [ "$(run_guard 'rm -rf /srv/data' auto)" = deny ]
  [ "$(run_guard 'rm -rf /srv/data' default)" = ask ]
  [ "$(run_guard 'git push --force' auto)" = deny ]
  out=$(printf '{"tool_name":"Bash","permission_mode":"auto","tool_input":{"command":"rm -r /srv/data"}}' | python3 "$G")
  [[ "$out" == *"trash <path>"* ]]
  [ "$(run_guard 'git push origin --delete old' auto)" = deny ]
  [ "$(run_guard 'gh repo delete me/x' auto)" = deny ]
  mkdir -p "$BATS_TEST_TMPDIR/p/.claude"; echo '\bpkill\b' > "$BATS_TEST_TMPDIR/p/.claude/irreversible-commands.txt"
  out=$(printf '{"tool_name":"Bash","permission_mode":"auto","tool_input":{"command":"pkill -f x"}}' \
    | CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/p" python3 "$G")
  [[ "$out" == *'"deny"'* && "$out" == *"kill <pid>"* ]]
}

@test "a variable set first to a plain path is read as that path; any doubt keeps it unknown" {
  while IFS='~' read -r cmd want; do
    got=$(run_guard "$(printf '%b' "$cmd")")
    [ "$got" = "$want" ] || { echo "'$cmd': want $want, got $got"; return 1; }
  done <<'TABLE'
S=/tmp/x; rm -rf $S/next~none
cd /srv; S=/tmp/x\nrm -rf "${S}/next"~none
S=/tmp/x; N=$S/a\necho hi > $N/f\nrm -rf $N~none
S=/srv/x; rm -rf $S/next~ask
S=/tmp/x; rm -rf $S/../../srv~ask
S=/tmp/x; S=/srv; rm -rf $S/next~ask
rm -rf $S/next; S=/tmp/x~ask
false && S=/tmp/x; rm -rf $S/next~ask
S=/tmp/x | true; rm -rf $S/next~ask
if a; then\nS=/tmp/x\nfi\nrm -rf $S/next~ask
S=/tmp/x; unset S; rm -rf $S/next~ask
S=/tmp/x; for S in /srv/*; do true; done; rm -rf $S~ask
S=/tmp/x; read S; rm -rf $S~ask
S=$(pwd); rm -rf $S/next~ask
S=/tmp/x; eval "$Z"; rm -rf $S~ask
TABLE
}
