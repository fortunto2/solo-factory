# Citations: verified, not remembered

AI-generated references have a high error rate: papers that do not exist, wrong authors,
invented DOIs. A wrong reference in a preprint is a correction you cannot send quietly.

## Rules

1. **Never write a BibTeX entry from memory.** Fetch it from a database by DOI or arXiv id.
2. **Cannot verify it? It does not go in.** Leave a visible placeholder
   (`\cite{PLACEHOLDER_author_year}  % TODO verify`) and tell the author how many there are.
3. **Existence, metadata, context.** Each entry passes three checks:
   - existence: the DOI/arXiv id resolves to a real work;
   - metadata: authors, year, venue, title match the canonical record;
   - context: the work really supports the sentence that cites it (read the abstract or the
     passage). A real paper cited for a claim it does not make is the most common failure.
4. **Cite primary sources.** Press, blogs and secondary surveys point you to the source;
   cite the source. If you must cite the report, write "as reported by".
5. **Prefer the published version** over the preprint when both exist, and say which
   version you read if it matters.

## Sources and how to query them

| Need | Source | Note |
|---|---|---|
| Any work, search and metadata | OpenAlex `api.openalex.org/works?search=…` | no key, good coverage |
| DOI to BibTeX | `curl -LH "Accept: application/x-bibtex" https://doi.org/<doi>` | Crossref/DataCite |
| arXiv | `export.arxiv.org/api/query?id_list=<id>` | check version and withdrawn status |
| Mathematics | zbMATH Open | |
| Computer science | DBLP, Semantic Scholar API | |
| Google Scholar | no API; open by hand | blocks automation |

Known-answer first: query each source with a work you know exists. A silent zero from a
tool that is broken or rate-limited looks the same as "no such paper".

## Search in code, not by hand

Run the literature sweep as a script (`scripts/lit_search.py`) against arXiv
(`export.arxiv.org/api/query`), OpenAlex and Crossref, plus IACR ePrint or DBLP where the
field uses them. A script is repeatable on submission day and leaves a record; a chat of
ad-hoc lookups does not.

- Write every hit to one table: DOI or arXiv id, title, authors, year, venue, citation count,
  source API, query. Merge duplicates by normalised DOI (lowercase, no `https://doi.org/`
  prefix); a preprint and its published version are one entry that names both.
- Log each query and its date in the journal. That log is the evidence behind "to our
  knowledge" and priority claims.
- Citation counts come from OpenAlex (`cited_by_count`), are dated, and rank what to read
  first; they never decide what is true. A young paper has few; a retracted one can have many.
- After the first sweep, walk the citation graph from the two or three closest hits: their
  reference lists (the work the field stands on) and their cited-by lists (work that extends
  or contests them). Keyword search misses both.
- Before citing a surprising or load-bearing result, check it was not retracted or corrected:
  Crossref lists notices in the record's `update-to` / `updated-by` fields. Open the notice
  before saying "retracted"; an expression of concern, or the removal of one, is not a retraction.

## Workflow

1. Search, collect candidates with DOI or arXiv id.
2. Resolve each id; compare title and authors with what you intend to say.
3. Read enough of the work to confirm the claim you attach to it.
4. Fetch BibTeX; keep keys consistent (`firstauthorYEARkeyword`).
5. Build, then check that every `\cite` has an entry and every entry is cited
   (`grep -o '\\cite[a-z]*{[^}]*}' main.tex`, compare with the `.bib` keys).
6. Before submission, re-run steps 2 and 3 on the whole list, preferably with a separate
   agent that has web access and sees only the paper and the bib. It returns KEEP, FIX,
   REPLACE or REMOVE per entry; a REPLACE or REMOVE goes to the author, never silently edited.

## Related-work hygiene

- Organise by question, not by paper. A paragraph opens on your synthesis (what is
  established, what is contested, what a newer result superseded) and spends citations to back
  it. If the first sentences of the paragraphs read as a list of author names, it is an
  annotated bibliography.
- Grade the evidence in the wording: a preprint is called a preprint, one group's finding is
  "reported by", a replicated result is stated plainly, an unresolved dispute gets both sides.
- A named gap points at what shows it is a gap (the search that found nothing, the result that
  stops short). "More work is needed" is not a gap.
- When the paper asks for a source that does not exist, because a claim fell apart or was
  never shown, say what happened to the claim instead of citing the nearest match.

- Search again on the day of submission for newer work on the exact question.
- Include results that make yours smaller. A reader finds them anyway.
- For priority claims ("first", "smallest known", "record"), record the search date and the
  queries in the journal and write "to our knowledge".
- Neighbouring teams whose data or method you measure: send them the draft before arXiv.
  Fold in their corrections, and thank them in the acknowledgements.
