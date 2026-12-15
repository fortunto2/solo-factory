---
name: solo-paper
description: Turn a research result (math, algorithms, video/audio, systems, measurements, datasets) into a solid preprint or conference paper, LaTeX (amsart/article) built locally with tectonic, written from the project's research journal, with figures and tables that carry the main claim, references verified against databases, every number traced to data, reviewed by a separate agent for errors and overclaims, privacy-linted, code and data with a DOI, then submitted to arXiv (endorsement, category, license, AI-use disclosure) or Hexagon (hexagonmath.org). Use when the user says "напиши статью", "препринт", "на архив", "arXiv", "оформи результат", "статья на конференцию", "куда подать статью", "хексагон", "Hexagon", "paper draft", "write this up", "проверь числа в статье", "графики для статьи", or a result is ready to be published, or it needs ORCID/Scholar/OpenReview, a DOI or promotion after publishing. Do NOT use for publishing datasets alone (use /open-dataset), for printable PDFs from markdown (use /pdf-print), or for blog posts (use /content-gen).
license: MIT
metadata:
  author: fortunto2
  version: "1.5.0"
  openclaw:
    emoji: "📄"
---

# paper: from a verified result to an arXiv preprint

A preprint is judged on the first page: a precise claim, its scope, and how a reader can
check it. Write it from what was recorded while the work happened (journals, logs, code),
not from memory, and publish nothing a reviewer has not tried to break. Most readers see
title, abstract, introduction and figures, in that order. Spend the care there.

## Before writing: is there a paper?

Yes if there is a **new, checkable statement** (theorem, classification, bound,
construction, reproducible measurement) that survived a literature check. No for a
leaderboard position, a polish of someone else's construction, or a negative result too
thin to stand alone (an appendix at most). Say which, in one line, before drafting.
Then write the claim as one sentence. If you cannot, there is no paper yet.

## Choose the venue (any field, not only mathematics)

| Result | First stop | Peer-reviewed target |
|---|---|---|
| Mathematics (lemma, classification, construction) | arXiv math.*; Hexagon (no endorsement, AI use declared: `references/hexagon.md`) | combinatorics journals (e.g. Electron. J. Combin., Discrete Math.) |
| Algorithms, systems, video/audio/vision | arXiv cs.* / eess.* (cs.CV, cs.MM, eess.IV, eess.AS) | conference **workshops** first (CVPR/ICCV/ECCV, ACM MM, ICASSP, ICIP, NeurIPS): shorter, faster, higher acceptance; then main tracks or journals |
| Security, networking, internet measurement | arXiv cs.CR / cs.NI | measurement and security workshops, then IMC / USENIX Security style venues |
| Astronomy, sky/sensor measurements | arXiv astro-ph.IM / astro-ph.EP; Research Notes of the AAS (short, fast) | PASP, MNRAS instrumentation papers, citizen-science journals |
| Biology, bioinformatics | bioRxiv / arXiv q-bio | field journals; method papers in Bioinformatics, PLOS Comput Biol |
| Tools, datasets, benchmarks | arXiv + DOI'd repo | dataset/benchmark tracks (NeurIPS D&B), JOSS for research software |

- A preprint establishes priority within days. Peer review is what counts as a
  publication in most evaluations, including talent/extraordinary-ability visas, grant
  panels and hiring. Plan both: the arXiv version and one reviewed venue.
- Check the venue's AI-use policy and anonymity rules before uploading the preprint;
  most allow arXiv, some restrict publicity during review.
- **Reviewing** for a conference or journal is a separate, citable professional activity.
  Volunteer for workshops in your area once you have one paper there; keep the
  invitation and confirmation emails.
- Conference papers usually need a registered author to present: travel, visa, fee.
  Check before submitting.

## Workflow

1. **Literature check first.** Search for newer work on the exact question: OpenAlex API
   (`api.openalex.org/works?search=…&sort=publication_date:desc`, no key), arXiv listing,
   zbMATH Open, the community site of the problem, a web search, run as a script that logs
   its queries and merges hits by DOI (`references/citations.md`). Feed each source a query
   with a known answer first: a silent zero is not "nothing new". Put what you found in
   the related-work paragraph, including results that make yours smaller.
2. **Claim register and acceptance contract.** Before prose, write `docs/paper-<slug>/claims.md`:
   10 to 20 checkable assertions, each with its source file. Headline claims, every number
   in the abstract, scope qualifiers the title must carry, figures that must exist and
   what each shows. "Writing is clear" is not an assertion; "every acronym is defined at
   first use" is. The final review is graded against this list.
3. **Skeleton from the journal.** goal → abstract/introduction; *what* lines in order →
   method (keep the dead ends that justify the final method); *result* lines → results,
   numbers verbatim; controls → their own subsection; *artifacts* → reproducibility.
4. **Figures and tables before prose.** Decide which result is a figure, which a table,
   which a schematic; one message each, the set one story. Rules, arc, style, blog/social variant:
   `references/figures.md`.
5. **Write.** LaTeX in `docs/paper-<slug>/main.tex`; `amsart` for mathematics, `article`
   otherwise. Build with `tectonic main.tex`; fix every Overfull/undefined warning.
   Abstract formula, scope and claim-strength rules, side-measurement budget:
   `references/writing-style.md`.
6. **References from databases only.** Never typed from memory; verify existence,
   metadata and that the source supports the sentence that cites it: `references/citations.md`.
7. **Numbers: known-answer, then recompute, then propagate.** Run the number-integrity
   routine in `references/review-checklist.md` whenever data or a method changes.
8. **Code and data with a DOI** (/open-dataset): public repo, CITATION.cff, release,
   Zenodo DOI; cite it in the paper. arXiv also accepts small ancillary files (`anc/`). The ordered
   release (companion folder with `verify.sh`, fresh-clone run, tag before PDF, DOIs, preprint
   server, index): `references/release-pipeline.md`. How to make the result checkable at all
   (known answer, certificate and independent checker, audited inputs): `references/computational-evidence.md`.
   Formal proofs (Lean, comparator, registries): `references/formal-proofs.md`.
9. **Final adversarial review by a separate agent that has the data.** Brief, output
   format (BLOCKER / SHOULD / NIT with line and fix), findings ledger and loop: `references/review-checklist.md`.
   Then a light /humanize pass on prose only, and diff every number before and after: identical.
10. **Privacy and embargo lint** on every public file (paper, CSVs, blog, repo) before
    anything goes out. Script in `references/review-checklist.md`.
11. **Submit** (outward-facing: the author decides). See below.

## Rules that cost us a correction once

- **Scope of every count.** Each number says which records and which method it covers
  ("12,345 of 20,000 domains scanned in week 3 with method A"). Subcounts must add up to
  the total or the text says why not.
- **Claims no stronger than the evidence.** An estimate is written as one ("our estimate
  puts it near X; not demonstrated"). Novelty is "to our knowledge". News is "as reported
  by X" or cites the primary source.
- **Do not break your own stated rules.** If the paper says "we omit ranks", search the
  PDF for ranks. If it defines a term, use that term everywhere.
- **Side measurements are small.** An optimisation attempt gets 2 to 3 sentences or an
  appendix, not a page, unless it changes the main result.
- **Corrections from neighbours go in before arXiv**, not after. Send the draft to
  the people whose work you measure or build on, and wait a few days.
- **One email per person**, and corrections go into the paper, not a second email.
- **Priority is checked on all branches of rival repos** and their ledgers on the day of
  publishing, and a changed claim is fixed in every published copy at once (see *Claims
  hygiene* in `references/after-publication.md`).
- **Links you publish are counted links** with a channel tag; DOIs in reference lists stay
  bare (see *Counted links* in the same file).

## arXiv submission

- **Author**: the human(s) who direct the work and take responsibility. AI systems are
  not authors; disclose their use in the text, e.g. "The search was designed and run
  with AI agents (…) under the author's direction".
- **Endorsement**: a first submission to a category usually needs an endorser, someone who
  has published in that category recently. Start the submission, get the endorsement code
  from arXiv, and email it to a suitable person: the authors of the paper you build on are
  the natural choice. Short note with the result and the PDF, no code unless asked. Draft
  the email; the author sends it.
- **Category**: the narrowest fitting primary (e.g. math.CO), at most one or two cross-lists.
- **License**: CC BY 4.0 matches open data and code.
- **Metadata**: title and abstract as plain text with TeX math; comments field gives the
  page count and "code: <DOI>".
- **Identity**: an ORCID linked to the arXiv account, and the same name form in the paper,
  CITATION.cff and Zenodo.

## After publication

Identity (ORCID, Scholar, OpenReview), indexing (Zenodo, Software Heritage), the journal
route when there is no arXiv endorser, outreach rules and evidence capture:
`references/after-publication.md`. Run its *every new work* table for each release.
Blog and press versions reuse the figures from `references/figures.md`, with numbers
re-checked against the paper.

## Verification (all must hold)

- `tectonic main.tex` builds with zero warnings.
- Every reference resolves (DOI/arXiv id opens the right work) and supports its sentence.
- Every number in the PDF, tables, figures, CSVs and blog appears in the data files, with
  its scope stated.
- The reviewer's BLOCKER list is empty and the SHOULD list is answered.
- The privacy lint is clean.
