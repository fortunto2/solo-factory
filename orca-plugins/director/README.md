# Director (Orca plugin)

A view from above over many agent tabs in [Orca](https://github.com/stablyai/orca): a right-sidebar
panel with three tabs, one question each.

- **Here**: pinned sessions; the task behind the focused worktree when the CLI knows one (next step,
  whose move), nothing when it does not; sessions by Workspace / Project / All, one frame per
  worktree, named by its folder (a nested checkout as outer/inner, a worktree as checkout · name), the
  focused one marked; workspaces whose folders hold the focused one are listed too, as folder above. A session belongs to the worktree of its open tab, a resumed chat
  shows once, and colour is what its agent does (blue working, yellow waiting on you). Runs of one
  automation fold into one row. Only chats with an open tab are listed (closing a tab in Orca drops it;
  a pin resumes one); Project and All keep the last day of them, plus tabs working or waiting now. A click jumps to the session's open tab; a closed one is resumed.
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
| `director --json` | the board: `loops`, `decisions`, `asks_total`, `totals`, `windows`, `automations`, `runs`, `bets`, `brain`, `run_starts` |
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
