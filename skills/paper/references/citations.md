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

- Search again on the day of submission for newer work on the exact question.
- Include results that make yours smaller. A reader finds them anyway.
- For priority claims ("first", "smallest known", "record"), record the search date and the
  queries in the journal and write "to our knowledge".
- Neighbouring teams whose data or method you measure: send them the draft before arXiv.
  Fold in their corrections, and thank them in the acknowledgements.
