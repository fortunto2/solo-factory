#!/usr/bin/env bats
# approve_tool.py — a tool call on the user's list waits for a yes in the approval window.

H="${BATS_TEST_DIRNAME}/../hooks/approve_tool.py"

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME/.claude"
  export CLAUDE_PROJECT_DIR="$BATS_TEST_TMPDIR/proj"; mkdir -p "$CLAUDE_PROJECT_DIR/.claude"
  printf '# outward\nmcp__mail__send_.*  red\nmcp__mail__delete_contact\nbash:mailroom\\.mjs\\s+send\\b yellow\n' > "$HOME/.claude/approve-tools.txt"
  export SOLO_APPROVE_BIN="$BATS_TEST_TMPDIR/approve"
}

fake() {  # $1: the JSON the window prints, $2: its exit code
  printf '#!/bin/sh\nprintf "%%s\\n" "$@" > %s/args\ncat > %s/body\necho %s\nexit %s\n' \
    "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" "'$1'" "$2" > "$SOLO_APPROVE_BIN"
  chmod +x "$SOLO_APPROVE_BIN"
}

bash_hook() {  # command -> decision word or "none"
  hook Bash "$(python3 -c 'import json,sys; print(json.dumps({"command":sys.argv[1]}))' "$1")"
}

hook() {  # tool, input JSON -> decision word or "none"
  python3 -c 'import json,sys; print(json.dumps({"tool_name":sys.argv[1],"tool_input":json.loads(sys.argv[2])}))' "$1" "$2" \
    | python3 "$H" | python3 -c 'import json,sys; d=sys.stdin.read().strip(); print(json.loads(d)["hookSpecificOutput"]["permissionDecision"] if d else "none")'
}

@test "a tool not on the list passes silently, and nothing is shown" {
  fake '{"approved": true}' 0
  [ "$(hook mcp__mail__list_emails '{}')" = none ]
  [ ! -f "$BATS_TEST_TMPDIR/args" ]
}

@test "a listed tool is allowed only on a yes, and the window shows who, the level and the text" {
  fake '{"approved": true, "how": "touch-id", "scope": "once", "comment": ""}' 0
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c","subject":"Hi","html":"<p>Hello &amp; bye</p>"}')" = allow ]
  grep -qx -- '!to=a@b.c' "$BATS_TEST_TMPDIR/args"
  grep -qx -- '#subject=Hi' "$BATS_TEST_TMPDIR/args"
  grep -qx -- red "$BATS_TEST_TMPDIR/args"
  grep -q 'Hello & bye' "$BATS_TEST_TMPDIR/body"
}

@test "a no, a liar and a missing window all deny" {
  fake '{"approved": false, "how": "refused", "comment": "не сейчас"}' 1
  [ "$(hook mcp__mail__delete_contact '{"id":"x"}')" = deny ]
  fake 'ok' 0
  [ "$(hook mcp__mail__send_email '{}')" = deny ]
  rm -f "$SOLO_APPROVE_BIN"
  [ "$(hook mcp__mail__send_email '{}')" = deny ]
}

@test "the regex matches the whole tool name" {
  fake '{"approved": true}' 0
  [ "$(hook mcp__mail__send_email_preview_x '{}')" = allow ]  # send_.* covers it: listed
  [ "$(hook mcp__other__mcp__mail__send_email '{}')" = none ]
}

@test "a bash: line catches the same action through a CLI, and nothing else in Bash" {
  fake '{"approved": false, "how": "refused"}' 1
  [ "$(bash_hook 'cd x && node cli/mailroom.mjs send --to a@b.c --subject hi')" = deny ]
  grep -q 'mailroom.mjs send' "$BATS_TEST_TMPDIR/body"
  [ "$(bash_hook 'node cli/mailroom.mjs received --limit 5')" = none ]
  [ "$(bash_hook 'ls -la')" = none ]
}
