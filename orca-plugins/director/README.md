# Director (Orca plugin)

A view from above over many agent tabs in [Orca](https://github.com/stablyai/orca): a right-sidebar
panel with three tabs, one question each.

- **Sessions** (its own panel, html, as it needs the pointer and real colours): where am I, and which
  Its **Backlog** view lists the registry's open topics (`director backlog`) by project, in the same colours: your move first, then due date, then freshness, three per project behind "+N more". Resting on a topic draws its card over the list (why, open items, whose move); a click or right click keeps it, with Open or Start chat, Done, Archive (`director close`, dropped not deleted) and In terminal. A topic's chat is a live session it lists or a live tab in a worktree linked to it; Start makes that worktree with a Claude agent briefed on the topic and links it (`director link`).
  chat next. The focused project on a plate; pinned chats on top, then pinned projects, the centre
  project (the one holding the director CLI), and the rest by last work, an order frozen for an 8-hour
  working session so groups do not jump. Each open chat shows its load 1-10 (`director weight`: context and output pace from its transcript, read in the background so a refresh never waits on it). Each project in its own pastel, kept for good in `~/.local/state/director/colours.json` (project checkout -> n, hue = n * 137.508 + 20), which a shell status line can read to paint the same hue; inside, the chat started first
  stays first. Only chats with an open tab are listed, marked working or your move; an automation's
  periodic runs are marked with a ↻, the newest 3 shown and the older behind one press. Resting the
  pointer on a chat for 0.1 s opens it; the wheel steps through chats with a soft tick and opens the
  one it stops on. A workspace seen before, and the last list on open, show at once.
- **Decide**: what broke, and what waits on me? Red automations with Run now, then the top of your
  asks queue, one line each; a press opens the row (detail, what happens if you do nothing, copy
  the command).
- **Machine**: how do the agents work? Loops (kept / rolled back in 24 h, metric), open run tabs
  per automation (Collect and close: final reports into one note, the newest tab stays), bets that
  resolve soon, notes between agents.

Write-up with the lessons and what else a plugin can do: https://rustman.org/wiki/orca-plugins/

## The rule: the panel computes nothing

Every number and action comes from one command, the **director CLI**, which your agents and cron
jobs can call too. The plugin only lays it out. The command is a setting (`director`: a path or a
name on PATH); it must answer:

| Call | Prints |
|------|--------|
| `director --json` | the board: `decisions`, `asks_total`, `totals`, `windows`, and any of `loops`, `automations`, `runs`, `bets`, `brain`, `run_starts`, `metrics` (a bar on top), `box` (an always-on agent's tab: its jobs and what it is not doing today), `views` (the Sessions views it can feed). A section the board leaves out is not drawn |
| `director here <worktree-path> [--sessions a,b]` | `{worktree, parent, topic}` for that tab (`topic` may be null) |
| `director collect <automation-id>` | `{ok, note, closed}`: write the runs' reports into one note, close done tabs |
| `director show <topic>` | a topic in full, as text: the panel runs it in a new terminal tab |
| `director --send` | the morning board sent wherever you read it (palette command) |

The exact shapes are the types in `src/protocol.ts`; `src/fixture.ts` is a made-up board to start
from. A topic's `ball` is `"you"` when the move is yours.

The reference implementation is a personal one over a file registry of topics, an asks queue and
loop ledgers (see the [harness lessons](https://rustman.org/course/)); anything that prints these
shapes works: a GitHub issues query, a Linear export, a folder of markdown files.

## Install

```sh
orca plugin dev load /path/to/solo-factory/orca-plugins/director
# prints the access it asks for and a fingerprint; re-run with --approve <fingerprint>
```

Then set the `director` setting to your command. Access it asks for: read and focus workspaces and
terminals, read agent status and the session history list (titles and times, never the
conversation), resume agents, run its own storage and settings.

## Layout rule

Use Orca's own widgets first: `Table` for anything with columns (aligned, truncates by itself),
`KeyValue` for label/value, `Tabs`, `List`. Hand-built `Row` + `Text` lines only for a row with
buttons, and then put the short label first: a ghost `Button` takes the whole width and squeezes
what follows into a one-letter column.

## Develop

```sh
npx tsc -p .                 # type-check (src/node.d.ts types the two Node modules used)
orca plugin test . --json    # src/panel.test.tsx against src/fixture.ts
orca plugin check . --json   # renders the panel in the scenarios of src/panel.check.ts
orca plugin shot local.director --panel director --width 380 --out panel.png
```
