# approve — the human says yes, not the agent

A macOS window an agent opens before an action that reaches other people or cannot be taken
back: a message, a broadcast, an unsubscribe, a deletion. The agent may prepare and request the
action; only the person at the Mac lets it go, with Touch ID (or the Mac password when Touch ID
cannot be used). An agent that can click the screen still cannot approve.

Rule it serves: `rules/harness-sensors.md`, "Outbound to people".

```bash
make approve-install          # swiftc -O → ~/.solo/bin/approve (macOS 13+, Xcode command line tools)
```

## Calling it

```bash
printf 'Hi! See you at 10?' | ~/.solo/bin/approve \
  --title "Send to Jane via Telegram?" --action "Yes, now" --always "Yes, always for Jane" --cancel "No" \
  --level yellow --kind send \
  --meta "!To=Jane Doe" --meta "!Known from=met at a meetup, 2026-09-30" \
  --meta "#telegram=@jane" --meta "#their time=Sat 10:40 Chicago" \
  --meta "Warmth=two-way chat" --meta "~Limits=0/3 today"
```

stdin is the message itself (or `--json` with `{"title", "body", "meta": [[k, v], …], "level"}`).

| Option | Effect |
|---|---|
| `--meta "K=V"` | a row of facts. `!K` large (the first is the headline), `#K` a badge, `~K` small grey, plain a detail row |
| `--level green\|yellow\|red` | how much attention it needs: tints the window, the stripe, the message frame, a badge. Default: red for `--kind delete`, yellow otherwise |
| `--kind send\|delete\|unsubscribe` | what the action is |
| `--always "<label>"` | a second yes button; the answer says `scope: always`, and what that covers is the caller's to decide |
| `--timeout N` | seconds until it closes itself as a refusal (default 180) |
| `--no-auth`, `--no-notify`, `--no-sound` | button only (tests); no banner; silent |

Settings in `~/.solo/approve.json` (optional): `{"sound": "Tink" | "off", "sound_yes": "Glass", "sound_no": "Bottle", "volume": 0.25, "notify": true}`. The answer has its own sound: a bright chime for yes, a dull one for no, none on a timeout; `"sound": "off"` silences all of them.

`"timeout"` there is the default for callers that pass no `--timeout`.

### Answering from a phone

`"remote": ["~/path/to/command", "arg"]` in the same file names a second answerer. It starts while
the window waits (at once when nobody touched the Mac for a minute, else after `"remote_after"`
seconds, 15 by default), gets `{"title", "body", "meta", "level", "kind", "asked_by", "timeout"}`
on stdin and prints `{"approved": bool, "comment": ""}`: exit `0` with true is a yes, `1` with false
a no, anything else means it could not ask and the window goes on waiting. The first answer wins;
SIGTERM means it was given at the Mac. `how` is then `remote` or `remote-no`.

A red request is never sent there, and a phone cannot give "always". The command must take the yes
from something an agent on this Mac cannot write: a messenger's callback signed with a secret that
lives on a server, not a file or an endpoint the Mac's own key can post to.

Stdout is one JSON line, the exit code says the same:

```json
{"approved": true, "how": "touch-id", "scope": "once", "comment": "shorter next time"}
```

`0` approved · `1` refused or timed out · `2` authentication failed or cancelled. Treat anything
else (no output, other text) as a no.

## The log, and OpenTelemetry

Every answer is appended to `~/.solo/approve.jsonl` with what the window showed: the facts
(to, subject, channel, session…), who asked (process chain, folder), how long it waited, the
comment, and the text as a SHA-256 prefix and a length, never the text itself.

```bash
~/.solo/bin/approve --log 20     # the last 20 answers, plus calls a policy let through
```

The same answer is an OpenTelemetry span (`service.name=solo-approve`, attributes
`approve.*`, `approve.fact.*`; start = window shown, end = answer), always written as OTLP/JSON to
`~/.solo/otel/approve.jsonl` (the Collector's `otlpjsonfile` receiver reads it later), and POSTed
to OTLP/HTTP when an endpoint is set: `OTEL_EXPORTER_OTLP_ENDPOINT` (+ `/v1/traces`),
`OTEL_EXPORTER_OTLP_TRACES_ENDPOINT`, or `"otlp_endpoint"` in `~/.solo/approve.json`;
`OTEL_EXPORTER_OTLP_HEADERS` for a hosted backend. Locally, e.g. Phoenix:
`phoenix serve`, then `"otlp_endpoint": "http://localhost:6006"`.

## What the window does, and why

- **The message comes first**, black on white in a frame of the level's colour, under the
  recipient's name; facts below it, who asked (process chain and folder, measured by the tool,
  not told by the caller) in the smallest type.
- **A finger is a yes.** Touch ID listens from the moment the window opens; the selected yes
  button sets the scope. Keys: ←/→ choose, Return presses, Esc is no, Tab to the comment.
- **It cannot be lost.** It stays on every desktop and over full-screen apps, comes back on top
  every 2 s, shows a shield in the menu bar while it waits, plays a quiet sound.
- **It does not take a sentence you were typing.** For 1.5 s after it appears it ignores Return
  and arrows.

## Around it

- `hooks/approve_tool.py` opens it before any tool call or shell command on a list the user keeps
  (`~/.claude/approve-tools.txt`, one regex per line, `bash:` for commands, then a level).
  Standing exceptions (a scheduled job, "yes, always" for one recipient) are policies in
  `~/.claude/approve-policies.json`: the same regex, the recipients (`"*"` = any), an optional
  folder, a daily cap; red calls only with `"red": true`. "Yes, always" is the button on the
  left, apart from no/now, and writes such a policy for that call's recipients; it is not offered
  for red calls or calls that do not name who they reach. Editing either file opens the window.
- A CLI that sends can call it itself (6-crm `peoplegraph send`, solomail `trash`/`unsubscribe`).

## Known limits

- An approval a caller stores as a file ("always", policies, pre-approved templates) is guarded by
  the hook only against the agent's own Edit/Write and obvious shell writes; a script it runs can
  still change it. Sign stored approvals with a key that needs user presence if that matters.
- macOS only. Without the tool, callers must fail closed (refuse), not open.
