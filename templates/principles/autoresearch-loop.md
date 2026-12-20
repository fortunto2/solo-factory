# Every track is a loop: evolution and entropy in one turn

Karpathy's autoresearch runs an agent against one fixed scorer: change the code, run the scorer,
keep the change if the number improved, revert it if not, log the result, repeat. Rinat
Abdullin's executable specs (Given events / When command / Then events) are the same idea for
behaviour: thousands of cheap checks that say whether the system still does what it promised.
This file applies both to ordinary product work, at three levels, and adds the second number
every turn has to watch: entropy.

## When a loop, and when not

A loop pays when the work will take more than one attempt and a number can say which attempt was
better: a funnel step, a benchmark, latency, a failure rate, a score, a record, the tokens a
harness spends. A one-off fix, a chore, a copy change or a layout tweak does not need one: write
the acceptance criteria, ship, done. Rule of thumb: the second time a track says "try again",
it gets a loop.

## The four parts

| Part | What it is | Rule |
|---|---|---|
| **Metric** | One number with a direction and a target (`period films finished per person, 31% -> 40%`) | One. A second number is a guard, not a co-metric |
| **Evaluator** | The command that prints it (`python3 scripts/period_finish.py --json`), committed before any change | Fixed for the life of the track. Changing it is its own commit (`evaluator: <why>`), never in the same commit as a change it judges |
| **Guards** | What must stay green: tests and specs, golden output, the entropy budget (below) | A change that moves the metric and breaks a guard is reverted |
| **Ledger** | One line per attempt: date, hypothesis, change (sha), metric before/after, kept or reverted, read-by date for slow metrics | Append-only (`docs/plan/<track>/ledger.jsonl`, or the product's `predictions.jsonl`) |

Measure the baseline **before** the first line of code. A number measured only after the change
has nothing to be compared with.

## One turn

1. Read the ledger: what was tried, what moved, what is still open.
2. One hypothesis, written before the change: "X causes the drop, so Y moves the metric up by Z".
3. The smallest change that tests it.
4. Run the evaluator and the guards.
5. Keep (commit, ledger line `kept`) or revert (`git checkout`/`git revert`, ledger line
   `reverted` with the number). A reverted attempt is a result, not a failure: the next
   hypothesis starts from it.
6. Slow metrics (store data, search impressions) get a `read_by` date; the next turn closes the
   lines whose date has passed as hit, miss or unknown.

Stop when the target is reached, after N turns without a gain (the cause-finding is wrong: go
back to research, do not stack a second fix), or when the budget is spent.

## Entropy: the second number

A loop that only watches its metric grows the code until nobody can change it. Every turn also
reads the entropy budget of its change, computed from git, not judged:

- lines added minus deleted, files added, new dependencies, new config options, new commands or
  places a human has to look;
- a kept change with a positive budget names what it replaced and deletes it in the same track,
  or says in its ledger line why the growth is the point.

Evolution is the metric moving the right way; entropy is the budget staying flat or falling. A
turn that buys one with the other is a trade, written down as one.

## Three levels, one shape

| Level | Metric | Evaluator | Ledger | Cadence |
|---|---|---|---|---|
| **Product** (the roadmap) | The product's loss: a weighted sum of terms (installs, retention, funnel steps, failures, money) | The product's loop script | `predictions.jsonl` | Daily, scheduled |
| **Track** (a plan) | One term of the loss, or a local number (latency, score) | A script committed in the track | `docs/plan/<track>/ledger.jsonl` | Per build session |
| **Harness** (the agent's tools) | Tokens before the first word, corrections per 100 messages | A preamble meter, the session metrics | The harness experiment log | Weekly |

The roadmap is derived, not written: the loss terms ranked by weight, the open tracks and bets
under each term with their predictions, the debts. A hand-written roadmap of tasks goes stale the
week it is written (one product's had 312 open tasks and 77 done, untouched for three months,
while its loop shipped daily); a list computed from the loss and the ledger cannot.

## Where it lives in the pipeline

- `/research` ends with the candidate metric: "which number would say this works, and is there an
  evaluator for it already?"
- `/plan` writes it into spec.md as a **Loop** section (metric, evaluator, baseline, target,
  guards) when the track qualifies; the first task commits the evaluator and the baseline.
- `/build` runs turns: hypothesis, change, evaluator, keep or revert, ledger line.
- `/review` reads the ledger: kept turns, reverted turns, the metric's path, the entropy budget.
- `/retro` reads every ledger: which hypotheses held, which evaluators had to change, which loops
  stalled. That is the input for improving the skills themselves.
