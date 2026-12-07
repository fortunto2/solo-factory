#!/usr/bin/env bats
# humanize_gate.py: mail to a person does not leave with AI tells in it.
# Drafts sent by id are fetched with a fake gws binary on PATH.

G="${BATS_TEST_DIRNAME}/../hooks/humanize_gate.py"

raw() {  # body -> base64url RFC 822 message
  python3 -c 'import base64,sys; from email.message import EmailMessage as M; m=M(); m["To"]="a@example.com"; m["Subject"]="s"; m.set_content(sys.argv[1]); print(base64.urlsafe_b64encode(m.as_bytes()).decode())' "$1"
}

bash_event() {  # command -> hook output
  python3 -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$1" | python3 "$G"
}

@test "a clean message passes silently" {
  r=$(raw "Hi Derick, thank you for the quick fix. The record now returns NXDOMAIN.")
  out=$(bash_event "gws-sd gmail users messages send --params '{\"userId\":\"me\"}' --json '{\"raw\":\"$r\"}'")
  [ -z "$out" ]
}

@test "an em dash and a stock phrase are denied with the lines to fix" {
  r=$(raw "Hi — it's worth noting that this is a game-changer.")
  out=$(bash_event "gws-sd gmail users drafts create --params '{\"userId\":\"me\"}' --json '{\"message\":{\"raw\":\"$r\"}}'")
  [[ "$out" == *'"deny"'* ]]
  [[ "$out" == *"em dash x1"* ]]
  [[ "$out" == *"worth noting"* ]]
  [[ "$out" == *"game-changer"* ]]
}

@test "quoted lines and the signature are not linted" {
  r=$(raw $'Thanks, fixed.\n\n> On Mon you wrote \xe2\x80\x94 seamless!\n-- \nleverage \xe2\x80\x94 sig')
  out=$(bash_event "gws gmail users messages send --json '{\"raw\":\"$r\"}'")
  [ -z "$out" ]
}

@test "drafts send by id fetches the draft and lints it" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  r=$(raw "Absolutely! I'd be happy to help.")
  printf '#!/bin/sh\necho "Using keyring"\necho %s\n' "'{\"message\":{\"raw\":\"$r\"}}'" > "$BATS_TEST_TMPDIR/bin/gws-test"
  chmod +x "$BATS_TEST_TMPDIR/bin/gws-test"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" out=$(PATH="$BATS_TEST_TMPDIR/bin:$PATH" bash_event "gws-test gmail users drafts send --params '{\"userId\":\"me\"}' --json '{\"id\":\"r1\"}'")
  [[ "$out" == *'"deny"'* ]]
  [[ "$out" == *"happy to help"* ]]
}

@test "a draft that cannot be fetched is reported unchecked, not passed" {
  out=$(PATH="/usr/bin:/bin" bash_event "gws-missing gmail users drafts send --json '{\"id\":\"r1\"}'")
  [[ "$out" == *"UNCHECKED"* ]]
  [[ "$out" != *'"deny"'* ]]
}

@test "an MCP send tool is linted on its body field; other tools are ignored" {
  ev='{"tool_name":"mcp__mailroom__send_email","tool_input":{"to":"a@example.com","body":"Let me be frank — this is robust."}}'
  out=$(echo "$ev" | python3 "$G")
  [[ "$out" == *'"deny"'* ]]
  out=$(echo '{"tool_name":"mcp__x__search","tool_input":{"body":"robust — seamless"}}' | python3 "$G")
  [ -z "$out" ]
}

@test "SOLO_HUMANIZE=off bypasses the gate" {
  r=$(raw "Hi — robust.")
  out=$(SOLO_HUMANIZE=off bash_event "gws gmail users messages send --json '{\"raw\":\"$r\"}'")
  [ -z "$out" ]
}

@test "commands that are not mail are ignored" {
  out=$(bash_event "echo 'robust — seamless' | gws gmail users messages list")
  [ -z "$out" ]
}
