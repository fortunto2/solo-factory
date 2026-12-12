# Director plugin: working on it

A trusted-worker Orca plugin. A new chat about it starts here (the panel's 🛠 button) and reads this
file first; `README.md` says what each view does, this file says how to change one.

## Layout

| Part | File | Holds |
|------|------|-------|
| Logic | the `director` CLI (path in the plugin's `director` setting) | registry, backlog, weights, goals, notes, stats: every rule and number |
| Worker | `src/worker.ts` | a thin adapter: calls the CLI and Orca's host API, caches, posts to panels |
| Contract | `src/protocol.ts` | every request and its types; one place |
| Sessions panel | `src/sessions.html` | the main UI: Chats, Backlog, Wiki, Brain (vanilla JS in a sandboxed frame) |
| Director panel | `src/panel.tsx`, `decide.tsx`, `machine.tsx` | Decide and Machine, in Orca components |

A rule that decides something (which project a topic belongs to, what counts as a run) belongs in the
CLI with a test there; the worker only maps and caches. Some still live in the worker: move them when
touching them.

## Loop

```bash
npx prettier --write src && npx tsc --noEmit -p .   # format, types
orca plugin test . && orca plugin check .           # component tests, manifest
orca plugin dev load . --approve <token>            # reload in the running Orca
orca plugin shot local.director --panel sessions --width 380 --out "$PWD/_work_s.png" --json
orca plugin dev request . here.get --data '{"scope":"All"}' --json   # answer under result.result
```

`shot` draws in the background without touching the window; it cannot hover, click or scroll, so
say plainly what was only seen in a shot. Delete `_work_*.png` before committing.

## Rules

- Before every reload run `./check.sh`: the panel's script parses (a broken brace once blanked the panel) and every
  request the panel sends has a `handle(...)` in `src/worker.ts` (an edit once cut `session.open` and no chat opened). Both 2026-12-12.

- Nothing on the panel moves from a click: fixed order, redraw only when the content changed.
- Colours come from one file the worker owns (`~/.local/state/director/colours.json`).
- Slow reads (weights, stats) run in the background and show the last value; a request never waits.
- Commit only this folder (`git commit -- orca-plugins/director`): other sessions stage files here too.

## Next

1. Split `sessions.html` (over 1000 lines) into modules: chats, backlog, notes, card, wheel.
2. Move Decide and Machine into it as views and delete the components panel.
3. Move the worker's rules into the CLI, with tests.
4. A Swarm view.
5. Revenue per app in Analytics: only Life2Film has a money key (`life2film.term.proceeds_usd`); the others need `asc` sales reports in the analytics loop first.
6. Check that the dashboard's `?p=` source ids match our product slugs (the card's "Analytics page" link assumes they do).
7. A solograph search view (Rustam asked for one).
9. Make it usable by anyone (Rustam, 2026-12-12: share it publicly on top of the solo stack). The panel is already
   public here; its brain, `harness/bin/director` (~1400 lines), is in the private solopreneur repo, and the worker
   hardcodes his setup: the dashboard URL, mail replies in `6-crm` with `gws-<box>`, loop-to-view regexes, the
   Life2Film bet ledger. Plan: move the CLI here as a uv tool, read the personal parts from a `director.toml` in the
   user's own repo (dashboard url, reply folder and draft command, bet ledgers, product names, view patterns), hide
   a view whose source is missing (no solomail: no Mail), and drop the harness-core dependency or make it optional.
8. Click-test what was only request-tested on 2026-12-12: mail reply/archive/unsubscribe/spam, loop Run/Open chat, the product card's dig chat, `[[link]]` clicks in the reader.
