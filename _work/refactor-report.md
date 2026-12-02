# Refactor run, solo-factory, 2026-12-02

Branch `fortunto2/refactor-solo-factory`, 19 commits on top of `main` (5280c83).
Nothing merged, nothing published. Version bumped to 1.105.0 with a CHANGELOG
entry (commit 16); `make plugin-publish` is left to whoever merges.

Final state: ruff, shellcheck, the pre-commit `ty` invocation and all ten repo
checkers pass, `check-shippable` included. bats: 625 cases, 0 failing (the
whole suite ran once at 623; the two cases added after it and every file
touched after it were re-run on their own, see "Checks").

## Result

| | before | after |
|---|---|---|
| Python functions over 150 lines (scripts, hooks, skill scripts) | 5: `gpb main` 580, `witness main` 256, `mutate main` 254, `memory_map audit_memory` 252, `gpb cmd_cycle` 217 | 0 (largest touched: `gpb build_parser` 130) |
| `scripts/solo-dev.sh` | 1032 lines | 938 |
| `scripts/solo-research.sh` | 485 lines, did not source `solo-lib.sh` | 391, sources it |
| Scripts with no test | `memory_map.py`, `solo-research.sh` among them | both tested (16 new bats cases) |
| bats | 608 passed, 1 failed, 38 files | 625 passed, 0 failed, 40 files |

## Baseline (before any change)

Raw outputs were kept in `_work/baseline/` and `_work/after/` until commit 17 removed
them from the tree; they are in the branch history at `032ea31`.

| check | result |
|---|---|
| ruff (scripts, hooks) | pass |
| ty, run bare on every Python file incl. extension-less | 19 diagnostics: 9 unresolved imports of `yaml`/`rich`/sibling modules (no deps in that invocation), 10 in `keycheck`, `mutate`, `solo-verify`. The pre-commit `ty` hook (`--with pyyaml --with rich ty check scripts/`) passes |
| shellcheck `-S warning` | pass |
| bats, `scripts/run-tests` | 608 passed, **1 failed**: `skill_frontmatter.bats` #9 |
| `check_skills.py` | **red** |
| `check-shippable` | **red**: 7 user-facing commits since 1.104.0 without a version bump |
| validate_triggers, check-sensor-contract, check-agents, check-promises, check-rules-budget, check-vacuous-tests, check-version, check-fixtures | pass |

Two reds had causes outside the code I was asked to refactor:

1. `skills/terminal-eyes` is a git submodule and was not initialised in this
   worktree, so `check_skills.py` saw a skill without `SKILL.md`. Fixed by
   `git submodule update --init skills/terminal-eyes`. Environment only, no commit.
2. With that fixed, `check_skills.py` and `skill_frontmatter.bats` #9 were still
   red **on main**: `html-video` and `video-reverse` were added without updating
   the count (70) in `plugin.json`, `CLAUDE.md` and README. Since both run in
   pre-commit, no commit was possible without either fixing the count or
   `--no-verify`. I fixed the count (commit 1). The check is untouched.

`check-shippable` was red because main carried seven user-facing commits
without a version bump. It is green after commit 16.

## What changed, per commit

1. **`1bf95ce` docs: skill count 70 -> 72.** `plugin.json`, `CLAUDE.md`, README
   badge, intro, Promotion section total and two rows, tree listing. Reason above.
2. **`d5adda0` memory_map: split `audit_memory` (252 lines).** One `_audit_*`
   function per hint family; `partition()` and `split_skills()` replace the
   same grouping code that the audit, the rich view and the plain view each
   had; loader steps for auto-memory, child files and skills became helpers
   (`load_memory_map` was at 149 of 150). Verified by capturing nine invocations
   (plain, rich, json, audit, all-projects, missing dir) on a fixture that hits
   every hint, before and after: identical. New `tests/memory_map.bats`, 7
   cases; 5 planted mutants in the new helpers all turn it red.
3. **`e8f9533` sensor-stop: one `block()`.** Two branches inlined the JSON that
   `block()` builds, because it was defined below them. `stop_gate.bats` 14/14.
4. **`7ca9fdd` mutate: split `main` (254 lines)** into `_changed_scope`,
   `_explicit_replacement`, `_green_baseline`, `_guard`, `_capability_probe`,
   `_run_mutants`, `_report`. A refusal prints its reason and raises a private
   `_Exit(code)` that `main` returns, so messages, their order and exit codes
   are unchanged. `mutate.bats` 38/38.
5. **`00ec3ce` witness: split `main` (256 lines)** into `_parse_args`,
   `_run_cells`, `_print_side_checks`, `_repair_gaps`, `_residual`. Same commit:
   `sha()` was defined identically in `mutate` and `witness`, now once in
   `_safe_edit.py`. `witness.bats` 35/35, `mutate.bats` 38/38.
6. **`331b743` solo-research shares the loop with solo-dev through solo-lib.**
   New in `solo-lib.sh`: `stage_check_done`, `find_next_stage`,
   `all_stages_done` (the "file exists or glob matches" test was written out
   seven times), `log_duration`, `launch_in_tmux` (48 identical lines in each
   launcher). Research's private copy of `log_entry` is gone. New
   `tests/research_pipeline.bats`, 7 cases; the 4 end-to-end ones pass unchanged
   on the scripts from before the commit.
7. **`2d47372` dead variables** in `solo-pipeline-status.sh` (8) and
   `pipeline-stop.sh` (2).
8. **`cba2d38` gpb: `main` (580 lines)** became `build_parser()` plus one
   `cmd_*` function per command and a `COMMANDS` table. Bodies moved by line
   range, not retyped. `board_rules.bats` 96/96.
9. **`4d75627` secret_guard: one `secret_id()`** for the redaction marker, the
   audit, and `keycheck --ids` (which consumes the ids the audit prints).
10. **`f176f38` gpb: split `cmd_cycle` (217 lines)** into `_cycle_status` and
    `_cycle_entry`. `board_rules.bats` 96/96.
11. **test: `launch_in_tmux`**, from the review. One bats case, mock tmux.
12. **this report** and the `_work/` evidence.
13. **cleanup after `/simplify`**, see the section below.
14. **this report, updated** (two commits).
16. **`95b70aa` release 1.105.0**: version, CHANGELOG, a test for glob stage
    checks. From the second review, see below.
17. **`_work/` reduced to this report.**
18. **nits from the third review**, see below.
19. **harness: `SOLO_TEST_JOBS` for `run-tests`**, two tests, and a case-log
    entry (`docs/harness-case-log.md`, top) on what this run got wrong and why.
    This is the one addition that is not a refactor: Found item 6 below, fixed.

## Checks, before and after

| check | before | after |
|---|---|---|
| ruff | pass | pass |
| ty (bare, all Python files) | 19 diagnostics | 19 diagnostics, the same ones |
| ty as pre-commit runs it | pass | pass (ran on every commit) |
| shellcheck `-S warning` | pass | pass |
| bats, whole suite | 608 passed, 1 failed, 38 files | 623 passed, 0 failed, 40 files (see note); 624 with the case added after the review |
| validate_triggers | 531/531 | 541/541 (the 10 extra are `terminal-eyes`, visible once the submodule is initialised) |
| check_skills.py | red | pass |
| check-shippable | red, 7 commits owe a bump | pass after the bump to 1.105.0 |
| check-vacuous-tests | 45 files, 0 findings | 47 files, 0 findings |
| check-sensor-contract, check-agents, check-promises, check-rules-budget, check-version, check-fixtures | pass | pass (check-version at 1.105.0) |

Note on the bats number. The full run (two files at a
time) printed 622 passed, 1 failed: `sensors.bats` #87, "a foreign GIT_DIR does
not decide what solo-verify verifies". That test runs `solo-verify` twice and
requires the same dirty-file scope both times; my runner wrote another output
file into `_work/after/bats/` between the two runs, and the assertion message
shows exactly that one file as the difference. Re-run alone on a still tree it
passes, which is where 623 and 0 comes from. `solo-verify` is not changed on
this branch.

After that full run, three commits followed. Each was checked by the files it
touches, run serially, not by a second full run: the cleanup commit
(`memory_map` 7/7, `research_pipeline` 8/8, `integration` 10/10, `mutate`
38/38), and the release commit (`research_pipeline` 9/9, `shippable` 14/14,
`skill_frontmatter` 9/9). The light check set was re-run on the final tree.

## Code review of the branch (`/code-review high`, diff against main)

No important defects. It read every hunk and compared each extracted helper
with the code it replaced. Three low-severity notes:

1. **Version not bumped** although `plugin.json`'s description changed. True
   and deliberate: see Risks.
2. **`launch_in_tmux` had no test.** Fixed in commit 11: a bats case with a mock
   `tmux` and dashboard script asserts the re-exec string (launch dir, script
   from `SCRIPT_DIR`, original arguments quoted, `--no-dashboard` last) and
   what goes to the log and status panes. Removing the `--no-dashboard` line
   turns it red.
3. **`mutate` leaves its crumb behind on the refusals that follow `_guard`**
   (probe did not change the file, suite stays green with the subject
   destroyed). Same as before the split: the old code returned 2 at the same
   points. Listed under Found, not changed.

After the review: `research_pipeline.bats` 8/8, vacuous-tests clean, and the
reviewer's own full `bats tests` run reported no `not ok` over 623 tests.


## Cleanup pass (`/simplify`: reuse, simplification, efficiency, altitude)

Applied in commit 13:

- `memory_map.py`: `MemoryFile.chars` re-read the file on every access, up to
  seven times per file with `--audit`; it is a `cached_property` now. The
  views pass their `Partition` to `audit_memory` instead of it being built
  twice (the second build was added by commit 2). Budget percentages are
  computed in one place. A dead-rule check stops at the first glob match
  instead of listing every match. Same nine golden outputs as before.
- `solo-research.sh`: its two remaining inline `[[ -f "$CHECK" ]]` tests call
  `stage_check_done`, as `solo-dev.sh` does.
- `launch_in_tmux` takes the calling script as an argument instead of reading
  `$0` from inside a sourced function; the test now pins the exact path.
- `mutate`: `_report` returns its code instead of raising; `_Exit` is for the
  steps that return a value, and its docstring says so.
- Two comments the splits left misleading (`witness`, `gpb`).

Skipped, with the reason:

- **`solo-dev.sh` calls `stage_check_done "$CHECK"` twice per iteration.** The
  circuit breaker runs between the two and can create the check file, so one
  cached answer could differ from two fresh ones.
- **`witness`: a result object for `_run_cells` and a print-only
  `_print_side_checks`.** Right direction; it trades two tuples for a new type
  and a wider `main`, more churn than the tuples cost today.
- **`mutate`: one exit mechanism everywhere.** `_main` returns its own
  refusals and helpers raise; that rule is now written down instead.
- **`gpb`: a second table for the keyless commands** (`rules`, `cycle`). Two
  `if`s are still shorter than the table.
- **`gpb cmd_owed` reads `state.json` three times, the test fixtures are
  rebuilt per test, mock setup is repeated across bats files, the tmux guard
  is still written in both launchers.** Not introduced by this branch, or
  outside the files it touches.

## Second code review (`/code-review high`, run by Rustam after the cleanup)

No serious bugs. Three nits, all applied:

1. **Scratch files in a public repo.** `_work/` held 72 files: raw check
   outputs and three one-off scripts, one of which skipped the bats hook and
   hard-coded this session's commit trailer. Removed from the tree in commit
   17; only this report stays, because the run was asked to commit it. Delete
   or move it to `docs/` on merge as you prefer.
2. **No version bump.** Bumped to 1.105.0 with a CHANGELOG entry that also
   covers the seven user-facing commits main already carried without one.
   `scripts/check-version --fix` synced `marketplace.json` and `pyproject.toml`.
   SKILL.md `metadata.version` of the board skill is not bumped: the run was
   told to keep every SKILL.md frontmatter identical. ClawHub will want it
   bumped before `make clawhub-publish S=board`.
3. **solo-research's glob-aware final status was a silent change.** Now in the
   CHANGELOG and pinned by a test (`all_stages_done` with a glob stage).

## Third code review (`/code-review` at max, finished after the branch was pushed)

It compared old and new code by running both and found no bug introduced by
the branch. Applied, commit 18:

- `gpb` grew from 1262 to 1312 lines and declared no long-module exemption, so
  `solo-verify` reported the growth as a failure against main. It now declares
  one with its reason (one stdlib file the skill ships).
- CHANGELOG said `memory_map.py` reads each file once. Only the character
  count is cached; line counts, imports and section scans still read. Reworded.
- CHANGELOG said nothing changes in what the tools print, while
  `solo-pipeline-status.sh` no longer dies on a state file without
  `pipeline:`. Now an entry of its own.
- `research_pipeline.bats` ran the launcher through `bash`, so the PATH bash
  (5.x) and not the script's `#!/bin/bash` (3.2 on macOS). It runs it by path now.
- README's directory tree said 48 skills and `marketplace.json` said 52. Both 72.

Not applied:

- `memory_map.bats` asserts absolute counts (`Always loaded (8 files`,
  `ordered 15`). The loader also reads `CLAUDE.md` on every ancestor of the
  test's temp dir, which a private HOME does not cover, so the file fails if
  TMPDIR sits under a directory that has one. Passes with the default TMPDIR.
- `solo-research.sh` no longer runs through a symlink placed outside
  `scripts/`, since it resolves `solo-lib.sh` next to `$0`. Same limit
  `solo-dev.sh` always had; the CHANGELOG names the dependency.
- `docs/harness-sensors.md` and `templates/principles/harness-engineering.md`
  say 57 skills. Dated prose, no check reads it.

Present on main before this branch, reproduced by the reviewer, not fixed here
(each is a behaviour change):

1. `solo-dev.sh`: the outer launcher's `trap cleanup_on_exit EXIT` fires when
   it exits after starting the tmux run, deleting the state file and stage
   markers under the pipeline that is still running. Detaching from the
   dashboard cancels the run. Shown with a mock tmux, not a real detach.
   Fix: `trap - EXIT` before that `exit 0`.
2. `gpb`: `call()` fails through `die()` (SystemExit), which `except Exception`
   does not catch. A 404 on the read-back after a successful post aborts with
   no id printed, and one unreadable thread aborts the whole `owed` listing.
3. `solo-dev.sh` 566 and 878, `solo-lib.sh` 146: `$(grep -c … || echo "0")`
   yields `0\n0` on no match, so the stale-plan auto-archive test never
   matches and one guard prints a bash syntax error.
4. `memory_map.py --audit` dies with a traceback on a rule whose `paths:` entry
   is absolute or empty; its BROKEN SYMLINK hint can never fire, because the
   loader drops dangling links before the audit sees them.
5. Confirmed by running, where this report had them as read from the code:
   the doubled rate-limit sleep, the `ITER_DIR` abort on a first-iteration
   redo, `calc_duration` reading UTC as local time, and the crumb `mutate`
   leaves after a capability-probe refusal.

## Not strictly behaviour-preserving (all unreachable today, listed so nobody is surprised)

- `solo-research.sh`: the final "all complete" test now also understands glob
  checks. Its two checks are plain files.
- `solo-dev.sh`, `solo-research.sh`: the unused `OUTPUT=$(cat "$OUTFILE")` is
  gone. Under `set -e` it would have aborted the loop if the file `tee` had just
  created was missing.
- `solo-pipeline-status.sh`: removing the unused `PIPELINE_TYPE=$(… grep …)`
  also removes a death-by-pipefail when a state file has no `pipeline:` field.
  Both launchers always write it.
- `gpb`: an unknown `args.cmd` would now raise `KeyError` instead of returning
  0. argparse rejects unknown commands before that.

## Left alone, and why

- **`scripts/solo-verify` (2398 lines).** It declares itself one stdlib file
  that strangers curl into their repos; splitting it breaks its one public
  promise. Its longest function is 149 lines. Not touched.
- **`memory_map.py` is 1013 lines (was 1005).** It also declares itself single-file.
  The split added function headers and docstrings about as fast as it removed
  duplication. The exemption comment was reworded, since "over by six" stopped
  being true.
- **`skills/mirror/scripts/mirror_collect.py` (1312), `skills/kindle/scripts/kindle.py` (1272), `gpb` (1310).**
  Over the module limit, no function over 150 after this run. Skill scripts are
  installed standalone, so splitting them is a packaging decision.
- **Research's rate-limit block is not merged with `check_rate_limit`.** They
  differ: see Found.
- **Shared session-path helper for the four `sensor-*.sh` hooks.**
  `stop_gate.bats` copies `sensor-stop.sh` alone into a fake hooks dir, so an
  unconditional `source` of a sibling fails there. Worth doing together with
  that test, not around it.
- **`fm()` frontmatter reader for `solo-pipeline-status.sh` / `solo-dashboard.sh`,
  and one Python helper for the four stage-parsing heredocs** in
  `pipeline-stop.sh` and `solo-pipeline-status.sh`. Neither script has tests
  and adopting `fm()` changes what happens on malformed state files.
- **`check_skills.py` / `validate_triggers.py` frontmatter parsing.** Same regex,
  different error behaviour on purpose; a shared module would carry both.
- **The git-environment scrub dict, copied in five scripts.**
  `list-env-sensitive-calls` counts a file as defended only if the scrub is in
  that file, so sharing it turns those files red.
- **`solo-codex.sh`'s unused `REVIEW_ISSUES`, the commented-out Codex block and
  `CODEX_LOG` in `solo-dev.sh`.** The first sits under pipefail (removing it
  changes when the script dies), the second is a documented off switch.
- **`ty` diagnostics in `keycheck` and `solo-verify`.** Present at baseline,
  unchanged, not part of the pre-commit gate's invocation.

## Found (not fixed: each is a behaviour change)

Items 1 to 4 were read from the code by me; the third review later reproduced 1 to 3 by running them.

1. **solo-dev sleeps twice as long as it logs on a rate limit.**
   `check_rate_limit` in `solo-lib.sh` doubles `RATE_LIMIT_BACKOFF` before
   returning, and `solo-dev.sh` sleeps after the call: the log says "waiting
   60s", the sleep is 120s. `solo-research.sh` sleeps first, then doubles.
2. **`solo-dev.sh` can abort on its first iteration on `<solo:redo/>`.** The
   redo branch reads `$ITER_DIR` under `set -u` before its first assignment,
   when build is not among the stages (`--from deploy|review`). No test covers it.
3. **`pipeline-stop.sh` `calc_duration` reads the UTC `started_at` as local
   time on macOS** (no `TZ=UTC`, unlike `time_ago` in the status script and
   `log_duration`). Durations in the hook are off by the UTC offset.
4. **`bighead log`, the status script, the dashboard and the stop hook fall
   back to `~/.solo/pipelines/solo-pipeline-<p>.log`,** a file nothing writes;
   both launchers log to `<project>/.solo/pipelines/pipeline.log`.
5. **`.claude-plugin/marketplace.json` says "52 skills"** in two descriptions.
   No check reads it. Left as is: it is store copy.
6. **`scripts/run-tests` had no way to cap its workers** (minimum 4, default one
   per core). Fixed in commit 19: `SOLO_TEST_JOBS=2 git commit …`.
7. `keycheck`, `check-version` and `solo-stream-fmt.py` have no tests.
8. **`mutate` keeps its crumb after a refusal that comes after the guard is
   installed** (capability probe says UNKNOWN). The file is restored, but the
   next run on it is refused until the crumb is removed by hand. From the review.

## How this run was checked, and where that is weaker than the repo's own gate

The machine was at load average 250 to 800 for the whole run and the
orchestrator asked for at most two workers. So:

- Every commit was made with `SKIP=bats-tests` (pre-commit's own switch); the
  merge should go through the normal hook. All
  other hooks ran on every commit: ruff, ruff-format, shellcheck, ty,
  validate_triggers, check_skills, vacuous-tests, env-sensitive-calls.
- Before each commit I ran the bats files that exercise what it touched,
  serially. The whole suite ran once at the end, two files at a time
  (a throwaway `xargs -P 2` runner, since removed).
- Two mistakes of mine, both caught: a commit made while `mutate.bats` was
  running (pre-commit stashes unstaged files, so part of that run saw the old
  file; the file was re-run in full afterwards), and an edit to `solo-dev.sh`
  while `integration.bats` was executing it (one false failure; 10/10 on a
  still tree).
- The irreversible-command guard refused an `rm -rf` inside a fixture script I
  wrote. I changed the script to build into a fresh `mktemp -d` instead of
  cleaning a fixed path.

## Risks for whoever merges

- **Version.** 1.105.0 is set on this branch. If main gets its own bump before
  the merge, `plugin.json`, `marketplace.json`, `pyproject.toml` and the top of
  `CHANGELOG.md` will conflict; keep the higher number and both entries.
  `uv.lock` still says 1.103.0, as it did on main.
- **`solo-research.sh` now needs `solo-lib.sh` beside it.** Both ship in
  `scripts/`, so the plugin is fine; anyone who copied the launcher alone is not.
- **`launch_in_tmux` is tested with a mock tmux only.** The two copies it
  replaced had no test at all. One real `solo-dev.sh` run with the dashboard is
  still worth doing before relying on it.
- **`hooks/sensor-stop.sh` and `hooks/pipeline-stop.sh` changed**, so the Stop
  gate will print HARNESS TOUCHED for this branch.
- **`gpb`, `mutate`, `witness` are loaded as modules by tests** that reach for
  `main`, `call`, `api_key`, `candidates`, `one_sided`, `read_crumb`,
  `write_crumb`. All still exist under those names.
- `skills/terminal-eyes` is initialised in this worktree only.
- `_work/refactor-report.md` is the only file left in `_work/`. Delete it or
  move it on merge if it should not live in a public repo.
