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

pol() {  # write the user's policies file
  printf '%s\n' "$1" > "$HOME/.claude/approve-policies.json"
}

@test "a policy lets a call through without the window, only for its recipients, up to per_day" {
  fake '{"approved": false, "how": "refused"}' 1
  pol '{"policies": [{"id": "weekly", "match": "mcp__mail__send_email", "to": ["a@b.c"], "per_day": 2, "red": true}]}'
  [ "$(hook mcp__mail__send_email '{"to":"A@b.c","text":"hi"}')" = allow ]
  [ ! -f "$BATS_TEST_TMPDIR/args" ]
  [ "$(hook mcp__mail__send_email '{"to":["a@b.c","x@y.z"],"text":"hi"}')" = deny ]  # x@y.z is not covered
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c","text":"hi"}')" = allow ]
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c","text":"hi"}')" = deny ]  # per_day used up
  [ "$(grep -c '"policy": "weekly"' "$HOME/.solo/approve-policy.jsonl")" = 2 ]
}

@test "a policy without red: true never covers a red call, and unknown recipients never match" {
  fake '{"approved": false, "how": "refused"}' 1
  pol '{"policies": [{"id": "p", "match": "mcp__mail__send_email", "to": ["a@b.c"]}, {"id": "q", "match": "mcp__mail__delete_contact", "to": ["a@b.c"]}]}'
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c"}')" = deny ]  # listed red
  [ "$(hook mcp__mail__delete_contact '{"id":"x"}')" = deny ]  # no recipients named
}

@test "yes, always saves a policy for these recipients; the next call needs no window" {
  fake '{"approved": true, "how": "touch-id", "scope": "always", "comment": "ok for her"}' 0
  [ "$(bash_hook 'node cli/mailroom.mjs send --to a@b.c --subject hi')" = allow ]
  grep -q -- '--always' "$BATS_TEST_TMPDIR/args"
  python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["policies"][0]; assert p["to"]==["a@b.c"] and p["match"].startswith("bash:"), p' "$HOME/.claude/approve-policies.json"
  fake '{"approved": false, "how": "refused"}' 1
  rm -f "$BATS_TEST_TMPDIR/args"
  [ "$(bash_hook 'node cli/mailroom.mjs send --to a@b.c --subject again')" = allow ]
  [ ! -f "$BATS_TEST_TMPDIR/args" ]
  [ "$(bash_hook 'node cli/mailroom.mjs send --to z@b.c --subject hi')" = deny ]
}

@test "no always button for a red call or a call without named recipients" {
  fake '{"approved": true, "how": "touch-id", "scope": "always"}' 0
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c"}')" = allow ]
  grep -qx -- '!to=a@b.c' "$BATS_TEST_TMPDIR/args"  # the window was shown with this call
  [ "$(grep -c -- '--always' "$BATS_TEST_TMPDIR/args")" = 0 ]
  [ "$(hook mcp__mail__delete_contact '{"id":"x"}')" = allow ]
  grep -qx -- '!id=x' "$BATS_TEST_TMPDIR/args" || grep -q -- 'id=x' "$BATS_TEST_TMPDIR/args"
  [ "$(grep -c -- '--always' "$BATS_TEST_TMPDIR/args")" = 0 ]
  [ ! -f "$HOME/.claude/approve-policies.json" ]
}

@test "changing the list or the policies needs the window; reading them does not" {
  fake '{"approved": false, "how": "refused"}' 1
  [ "$(hook Edit '{"file_path":"/x/.claude/approve-policies.json","old_string":"a","new_string":"b"}')" = deny ]
  grep -qx red "$BATS_TEST_TMPDIR/args"
  [ "$(hook Write '{"file_path":"/x/approve-tools.txt","content":""}')" = deny ]
  [ "$(bash_hook "echo 'x' >> ~/.claude/approve-tools.txt")" = deny ]
  [ "$(bash_hook "sed -i '' 1d people/send-approvals.yaml")" = deny ]
  [ "$(bash_hook 'cat ~/.claude/approve-tools.txt 2>/dev/null | head')" = none ]
  [ "$(hook Edit '{"file_path":"/x/README.md","old_string":"a","new_string":"b"}')" = none ]
}

@test "a shell send shows who it reaches, the subject and the session, so the log can say what went where" {
  fake '{"approved": false, "how": "refused"}' 1
  python3 -c 'import json; print(json.dumps({"tool_name":"Bash","session_id":"s-123","tool_input":{"command":"curl -X POST https://mailroom.life2film.com/api/emails -d \"{\\\"to\\\":[\\\"Info@Ex.com\\\"],\\\"subject\\\":\\\"sandbox\\\"}\"; node cli/mailroom.mjs send"}}))' \
    | python3 "$H" | grep -q '"deny"'
  grep -qx -- '!Кому=info@ex.com' "$BATS_TEST_TMPDIR/args"
  grep -qx -- '#Тема=sandbox' "$BATS_TEST_TMPDIR/args"
  grep -qx -- '~Сессия=s-123' "$BATS_TEST_TMPDIR/args"
}

@test "the file that names the phone's answerer needs the window; the approval log does not" {
  fake '{"approved": false, "how": "refused"}' 1
  [ "$(hook Write '{"file_path":"/x/.solo/approve.json","content":"{}"}')" = deny ]
  grep -qx red "$BATS_TEST_TMPDIR/args"
  [ "$(bash_hook "echo '{}' > ~/.solo/approve.json")" = deny ]
  [ "$(bash_hook 'python3 stats.py ~/.solo/approve.jsonl')" = none ]
}

@test "the wait fits the hook's own timeout: short without --wait, longer only where hooks.json says so" {
  fake '{"approved": true, "how": "remote"}' 0
  [ "$(hook mcp__mail__send_email '{"to":"a@b.c"}')" = allow ]
  grep -qx -- 162 "$BATS_TEST_TMPDIR/args"
  echo '{"tool_name":"mcp__mail__send_email","tool_input":{"to":"a@b.c"}}' | python3 "$H" --wait 560 | grep -q '"allow"'
  grep -qx -- 552 "$BATS_TEST_TMPDIR/args"
  python3 - "$BATS_TEST_DIRNAME/../hooks/hooks.json" <<'PY'
import json, re, sys
hooks = [h for g in json.load(open(sys.argv[1]))["hooks"]["PreToolUse"] for h in g["hooks"] if "approve_tool.py" in h["command"]]
assert hooks
for h in hooks:
    wait = int((re.search(r"--wait (\d+)", h["command"]) or [0, 170])[1])
    assert wait + 5 <= h["timeout"], h
PY
}

@test "a shell send shows the words that go out, not only the script: file, --body, base64 raw" {
  fake '{"approved": true, "how": "touch-id"}' 0
  mkdir -p "$BATS_TEST_TMPDIR/w/drafts"
  printf 'To: jane@example.com\nSubject: Hi\n\nDear Jane, the numbers are in.\n' > "$BATS_TEST_TMPDIR/w/drafts/jane.txt"
  [ "$(bash_hook "cd $BATS_TEST_TMPDIR/w && f=drafts/jane.txt; node mailroom.mjs send --from-file \$f")" = allow ]
  grep -q 'Dear Jane, the numbers are in.' "$BATS_TEST_TMPDIR/body"
  grep -q '──── команда ────' "$BATS_TEST_TMPDIR/body"
  grep -qx -- '!Кому=jane@example.com' "$BATS_TEST_TMPDIR/args"

  [ "$(bash_hook "node mailroom.mjs send --to a@b.c --body 'Short note for Bob'")" = allow ]
  grep -q 'Short note for Bob' "$BATS_TEST_TMPDIR/body"

  raw=$(python3 -c 'import base64;from email.message import EmailMessage as M;m=M();m["To"]="x@y.z";m["Subject"]="S";m.set_content("Encoded hello");print(base64.urlsafe_b64encode(m.as_bytes()).decode())')
  [ "$(bash_hook "node mailroom.mjs send --json '{\"raw\":\"$raw\"}'")" = allow ]
  grep -q 'Encoded hello' "$BATS_TEST_TMPDIR/body"
  grep -q 'To: x@y.z' "$BATS_TEST_TMPDIR/body"

  [ "$(bash_hook "node mailroom.mjs send --id 42")" = allow ]
  grep -q 'текста письма в команде не видно' "$BATS_TEST_TMPDIR/body"
}
