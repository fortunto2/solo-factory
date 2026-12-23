# Workflows

Saved Claude Code workflows shipped with the plugin. A workflow is a script that fans work out
to subagents in a fixed shape; these run as `/solo:<name>`. All but `fix-batches` are read-only:
they return a result, the caller decides what to change. `fix-batches` writes to branches and never merges.

| Workflow | Use it when | Shape |
|---|---|---|
| `verify-claims` | a number is about to reach a person or a journal | each claim measured again blind, then attacked; `holds` / `rejected` / `unverified` |
| `dream` | memory notes may have drifted from reality; the week's failures were counted but not understood | per note: check its claims against the sources, attack every proposed change, then one pass across the set for duplicates and index drift. With `failures: "<command>"` (a JSON failure report: modes with hit counts and per-detector `file:line` evidence) one agent per top mode reads its evidence, confirms or rejects the detector's hits, and names the root cause and the lowest layer to fix |
| `deep-review` | a whole product, set of papers (`kind: "papers"`) or documentation (`kind: "docs"`) needs reading, not a diff; a weekly limit is about to expire unused | a scout splits the scope, one reviewer per area and per user scenario, a fresh agent attacks the findings and the proposed fixes, one editor confirms the serious ones in the source and writes the report to `out` with batches that share no files |
| `fix-batches` | a `deep-review` report is worth acting on | per batch: recheck, fix in its own worktree with a test per fix, a fresh critic, one repair round; returns branches and their state |
| `log-review` | choosing what to fix in a service that logs its calls | health against the previous window, four angles of candidates, each re-measured and dated against fixes already made, ranked by occurrences per week over effort |

None of them names a path, a table or a host. The caller passes where the truth lives
(`sources`, `memory`, `log`, `known`), so the same script works in any project.

Neither review workflow runs builds; `fix-batches` does, one batch at a time unless `parallel` says otherwise,
and sends them through `run` when the machine has a build queue. Start both from the repository they work on.

Cost, measured: `dream` about 225k tokens a note, `verify-claims` two agents a claim. Run them
where the limit has room, and pass `model` / `effort` when the session's default is too dear.
A scheduled job (`claude -p`) starts one by name in its prompt; the `ultracode` keyword does not
trigger there.
