# Release pipeline: from a gated draft to a citable record, in order

Not only for mathematics: the same order serves a measurement study, a dataset, a tool or a
survey. Each step names what it produces and what it must not skip. Steps 4 to 9 are outward
(the author's go); everything before them is reversible and is done in full first, so the
outward part shrinks to one prepared command per step.

## 0. One plan file, one journal

- The release steps live in one file next to the paper (`RELEASE.md`), written as copy-paste
  blocks with `set -euo pipefail`, fresh `mktemp -d` work directories and no secret ever printed.
  A step that needs the author's go is prepared down to its command and marked as such.
- Every step that ran gets a dated journal line with its identifiers (commit, tag, DOI, record
  id). A result that lives only in a chat is lost.

## 1. Gate rounds until both critics pass in the same round

- Two fresh critics of different model families get the artifact (PDF, data, code, the public
  folder), never the author's conclusion. Fix every finding, rerun the round on what changed,
  ship only when both say PASS in one round. The same finding three rounds running goes to the
  human. Details: `review-checklist.md` section 4.
- Have a critic re-derive the key numbers independently; a matching number reached by a second
  route is worth more than a careful read.

## 2. The companion: what a reader reruns

- One public folder per result: README (kind, statement, value, status, pinned sources, DOI,
  **Inputs**, **Not covered**) and a `verify.sh` that fetches every external input by URL and
  checks its SHA-256 before use, then prints PASS/FAIL and exits nonzero on any mismatch.
- **Inputs** lists every number, table, lemma or certificate you did not compute, with how you
  checked it, or "trusted, unchecked" in so many words. An unchecked input is a task before a
  claim that rests on it: published bounds have been wrong because they imported one.
- **Fresh clone on another machine**, not the authoring one: clone the tag, run `verify.sh`,
  record wall time and peak memory in the README ("fresh clone on one commodity machine, 1.1 min,
  peak 0.11 GB, PASS"). The first fresh run usually finds a missing prerequisite (a Python
  package, a toolchain); fix the README's prerequisites, not the box.

## 3. Freeze: tag first, then the PDF that names it

- Push the companion, tag it (`<topic>-v1`), and only then write the tag into the paper. Keep a
  placeholder macro (`\newcommand{\companiontag}{TAG}`) during drafting and make the release
  build refuse it (`RELEASE=1` fails while `TAG` remains), so a PDF pointing at a moving branch
  cannot ship.
- Check that every link in the built PDF resolves (HTTP 200) before any deposit.

## 4. DOI (Zenodo) for every artifact that will be cited

- Paper: PDF + source zip, `upload_type: publication / preprint`, CC BY 4.0. Code or a formal
  proof: the tag's `git archive` zip, `upload_type: software`, the repository's licence.
- Two-phase deposit: create a draft with a reserved DOI, inspect it, publish only with an explicit
  `GO=1`. The script refuses to send credentials to another origin and never stores them.
- `related_identifiers` tie the graph together: the paper `references` the works it builds on,
  `isSupplementedBy` its companion (URL at the tag), software `isSupplementTo` its paper.
- The AI-use note in the deposit is the paper's own "Use of AI" paragraph, copied, never a new
  wording: two descriptions of one process will disagree.
- Each record has a version DOI and a concept DOI (all versions). READMEs cite the concept DOI;
  the paper cites the version it used.

## 5. GitHub release on the same tag

Release notes: one sentence of what it is, the check that passed (with numbers), the version
DOI. Then add the concept DOI to the repository README ("Citation" section).

## 6. Preprint server

Hexagon: `hexagon.md` (form labels, inlined bibliography, ASCII source, compile preview, the
author's declarations). arXiv: SKILL.md. Compare the server's compiled preview against your PDF
mechanically (page count, every headline number, no `??`) before the final commit.

## 7. Formal proofs, if any

Lean releases and registries: `formal-proofs.md`.

## 8. Index and records

- The public index of results gets the folder and one table row the same day (what `verify.sh`
  runs, how long). Unpublished work never gets a folder before it ships.
- The project's records file gets one dated line per release with every identifier.
- Run the *Every new work* table in `after-publication.md` (ORCID, Scholar, citation watch).

## 9. Outreach last

Letters to people whose work you measured or corrected go after the record exists, so they can
cite it; one email per person (`after-publication.md`).

## What tends to go wrong

| Failure | Guard |
|---|---|
| PDF links a branch that later moves | tag first, placeholder macro, release build refuses it |
| Deposit text differs from the paper | copy abstract and AI-use text from the source, never retype |
| A form's helper label ends up in the public abstract | strip labels in the deposit script, compare the stored metadata after commit |
| Fresh machine lacks a dependency the author's machine had | fresh-clone run before the DOI, prerequisites in the README |
| Unicode in sources breaks a pdfLaTeX server | ASCII check on the exact zip you upload; fix only the package copy if the release PDF is already frozen |
| A cited number came from someone else's error | Inputs block with how each was checked |
