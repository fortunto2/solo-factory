# Gate rounds: two fresh critics until both pass

For any change that is hard to take back or that others will rely on: a large feature, a
refactor of shared code, a release, a public claim, a paper, a certificate, a migration.

## The loop

0. **Before the critics: `/simplify`, then `/code-review`** (the built-in skills), on the diff.
   They tidy and catch the obvious; the critic rounds then spend themselves on what those
   miss. Code only; for a text or a claim, start at 1.
1. **Two critics, two model families.** One fresh agent of the family that wrote the work
   (a new context, not the author's session) and one of another family (a second CLI or
   API model). Different families miss different things: in measured runs the second
   family found rigor and CLI-contract bugs the first passed, and the first caught
   overclaims in text the second passed.
2. **Give them the artifact, not the author's conclusion.** The diff, the code, the text,
   the commands to reproduce; ask for a verdict PASS / FIX / FAIL with numbered findings,
   each with a concrete failure (input → wrong output, sentence → why it is false).
3. **FIX or FAIL → fix every finding**, or answer it in writing with a reason, in the
   journal or the PR. Then a **new round with fresh critics** on what changed since the
   last round, plus anything the fixes could have broken.
4. **Ship only when both say PASS in the same round.** One PASS and one FIX is not a pass.
   The same finding argued for three rounds goes to the human (`/build`, rule 10).
5. **Log each round**: round number, each critic's verdict, the findings, the fix commit.
   A finding the gate caught is a test or a lint rule afterwards, so the next change
   cannot repeat it.

## Scale it to the change

- Small, reversible change (a typo, a local script): no gate, normal review.
- A feature or a shared-code change: the loop above on the diff and its tests.
- Anything outward (release, public text, a claim of a result): the loop above, plus a
  privacy pass and a check that nothing private or unreleased leaks.

## What the critics check first

- **Correctness:** a concrete input that breaks it; edge cases; rounding and overflow.
- **Contracts:** strict argument parsing, exit codes, an unknown option is an error, a
  negative control produces FAIL.
- **Claims:** every number traced to a run; every "first" or "new" checked against prior
  work; every borrowed piece credited and named as borrowed.
- **Inputs:** what the work takes from outside (a constant, a library, a lemma, another
  person's result) and whether it was checked.

Typical cost: 2-5 rounds. Measured in one weekend of releases: the rounds caught a false PASS
from a lax CLI, an integer overflow, a rounding gap in a bound, and a miscited source, all
before publication.
