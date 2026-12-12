# Review checklist: numbers, adversarial review, privacy lint

A green build and a clean read-through do not mean the numbers are right. These checks
are mandatory before a paper, its CSVs, its blog post or any press material goes out.

## 1. Known-answer before recompute

A recomputed number counts only after the old method, run on the old data, reproduces the
old published number exactly. Only then run the same method on the new data.

1. Freeze the old data snapshot and the old script (git tag or copied directory).
2. Run the old script on the old snapshot. Compare every old number to the draft. Any
   difference means the script or the snapshot is not what produced the draft: stop and
   find out why.
3. Run the same script on the new data. Differences are now due to the data, not the method.
4. Record both runs in the journal: command, input hash, output.

If the method changes too, do it as a third step with its own comparison, so each change
is attributed.

## 2. Data changed: propagate to every derived number

A rescan, extra selectors, a new filter or a fixed bug changes more than the headline.
Subcounts, percentages, ratios, table cells, ranges, "N of M" statements and figure
labels are all derived.

1. List every derived number from the old data: `grep -nE '[0-9][0-9,.]*' main.tex`, plus
   the table files, press CSVs, blog source, README and the abstract.
2. For each one, either recompute it from the new data or mark it as unchanged and say why.
3. Search for the old values after the update (`grep -rn "12,345"`): none may remain
   unless intended. Search also for rounded forms (`33.5k`, `34 thousand`).
4. Check each count's scope sentence still describes the new data (which records, which
   method, which date).
5. Rebuild figures from the script, never edit a number inside a figure by hand.

## 3. Number table (the paper's claim ledger)

Keep `docs/paper-<slug>/numbers.csv`: `id, value, where_in_paper, source_file, how_computed, scope`.
Every number in text, table, caption, abstract and figure has a row. The reviewer and the
author use it. Generating tables and inline values from the data with a script
(`\input{generated/numbers.tex}`) removes a class of transcription errors; do it where
the paper has more than a handful of numbers.

## 4. Final adversarial review by a separate agent that has the data

The agent that wrote the paper believes its own numbers. Use a fresh agent (strongest
model available, no conversation history) that gets only: the `.tex` sources, the built
PDF text, tables and CSVs meant for the press, the blog draft, the raw data and result
files, and `claims.md`. Do not give it the journal's conclusions or the writer's summary.

Prompt skeleton:

```
You are a hostile reviewer with the data. For every number in the abstract, text,
tables, captions, figures and press files: find it in the data, recompute it with a
script, and report match or mismatch. Also check: scope of each count stated; subcounts
add up; claims stronger than the evidence; novelty and news claims sourced; rules the
paper states about itself are not broken; side measurements proportionate; every
figure's labelled numbers equal the text; citations support their sentences.
Output one line per finding: SEVERITY | file:line | what is wrong | exact fix.
SEVERITY is BLOCKER (wrong or unsupported number or claim), SHOULD (misleading or
missing scope), NIT (style). End with the count of each and a PASS/FAIL.
```

Loop: fix every BLOCKER, answer or fix every SHOULD, run the reviewer again on the fixed
files with a fresh agent, until zero BLOCKERs. Keep each round's report in the repo
(`review/round-N.md`). Do not argue a finding away without a recomputation. A real run of
this step found subcounts computed before a rescan: the headline had been updated and the
breakdown had not.

Reviewer must not be told what the answer should be, and must not edit the paper.

**Findings ledger.** Keep `review/findings.md`, one row per finding: id, severity, file:line,
what is wrong, status. Status moves `open` to `fixed` (say what changed), `answered` (the
text now handles it, with where) or `rejected` (with the recomputation that shows the finding
wrong). The writer sets the status; only the next fresh reviewer may close a row, by
re-checking it against the new files. A row closed by the author alone does not count. An
open BLOCKER stops the submission; an open SHOULD needs an `answered` or `rejected` row. A
reviewer reports only what it traced to a file or a recomputation; a value it cannot find is
a question for the writer, not a finding.

**Literal against derived.** A number typed by hand in one place and generated from data in
another is a SHOULD even when the two agree today: the next rescan splits them. Generate
both, or reference one.

## 5. Claim audit lenses (what the reviewer looks for)

| Failure | Example |
|---|---|
| Number drift | text says 85.3, data says 84.7 (only standard rounding to displayed precision is allowed) |
| Best-case reporting | the best run reported where the mean was meant |
| Config mismatch | compared methods run with different settings or data |
| Aggregation mismatch | "averaged over 5 runs", files show 3 |
| Delta error | "improves by 15%" while the arithmetic gives 12.8% (check relative vs absolute) |
| Caption vs content | caption describes something the figure does not show |
| Scope overclaim | "consistently" from two datasets; "all" from a sample |
| Estimate as fact | extrapolation written without "estimate" and without the basis |
| Novelty or news unsourced | "first", "record", "reported" without a source and date |
| Self-contradiction | the paper says it omits X and then shows X |
| Proportion | a side experiment gets a page |
| Citation context | a real paper cited for a claim it does not make |

For theory-heavy or scope-heavy papers, add a round where the reviewer is asked only for
the single strongest argument that the main claim is false, and the author answers it in
the text or narrows the claim.

## 6. Visual pass

Rasterise the PDF pages (`pdftoppm -png`), open the images and look: figure legibility,
caption matches figure, orphaned headers, tables breaking across pages, consistent
palette and fonts, readable in greyscale. Report page and location for each defect. A
source-level check does not substitute for looking at the rendered page.

## 7. Privacy and embargo lint on public files

Before anything goes to a public repo, arXiv, a blog or a press contact. Keep a private
`.privacy-terms` file outside the public tree (one regex per line: personal names that
should not appear, home paths, private project names, internal hostnames, email
addresses, tokens, embargoed partner names) and run:

```bash
# files that will be public: paper sources, built PDF text, CSVs, blog, README, repo
pdftotext main.pdf - | grep -nEf ~/.privacy-terms
grep -rnEf ~/.privacy-terms --exclude-dir=.git docs/paper-<slug> data/public blog/
grep -rnE '/Users/|/home/[a-z]+|@[a-z0-9.-]+\.(com|org|net)|(api|secret|token)[_-]?key' \
  --exclude-dir=.git docs/paper-<slug>
exiftool main.pdf | grep -iE 'author|creator|producer|title'   # PDF metadata
git log --format='%an <%ae>' | sort -u                          # commit identities
```

Also check: figures embed no usernames or paths in screenshots; CSVs contain no raw
personal data or third-party identifiers beyond what the paper's disclosure allows;
embargoed material (a vendor's unpatched issue, a partner's name before the agreed date)
is absent; responsible-disclosure timelines in the text match what was actually sent.
Run it against the built artifacts, not only the sources. A hit blocks the release until
the author decides.

## 8. Before-submit gate

- [ ] Build: zero warnings.
- [ ] Known-answer reproduced for every recomputed number (section 1).
- [ ] No stale values after a data change (section 2).
- [ ] `numbers.csv` complete; reviewer found zero BLOCKERs (section 4).
- [ ] Every figure number equals the text (see `figures.md`).
- [ ] Citations verified (see `citations.md`).
- [ ] Neighbour corrections folded in; privacy lint clean (section 7).
- [ ] AI-use disclosure, code DOI, licence, ORCID present.
