# Hexagon (hexagonmath.org): preprints in mathematics and theoretical CS

A repository run by the Hexagon Mathematics Foundation (public beta since late 2026),
made for the period when AI changed mathematical research. Use it for mathematics and
theoretical CS when arXiv is blocked on endorsement, or next to arXiv: a work may be on both.
Not for applied security, systems or ML papers (off topic; use arXiv cs.*).

## What it is and is not

- No peer review. Moderation (about 48 h, weekdays) checks that the source compiles, the work is
  scholarly mathematics / theoretical CS, and it is not abusive. Acceptance is not a judgment of
  correctness or novelty. Counts as a preprint, like arXiv, not as a publication.
- AI systems cannot be contributors, and AI-written work is accepted only with an honest
  declaration (below). Rivals and AI-assisted researchers already post records here: include
  `hexagonmath.org` (search, `/api/v1`, `/feeds`) in every priority check.
- Each version gets a permanent id `hexagon:YYMM.NNNNN` (DOIs planned). Withdrawing keeps the
  record and history public and removes the files.

## Search and API (check it often)

Rival and AI-assisted results often appear here before arXiv, so search it in every literature
and priority check, and watch it in recurring rival scans.

- **MCP (read-only, no auth):** `https://hexagonmath.org/mcp`, Streamable HTTP; tools
  `search_works`, `get_work` (declarations, versions, links), `get_source` (read the TeX),
  `list_subjects`. Add per project in `.mcp.json`:
  `{"mcpServers": {"hexagon": {"type": "http", "url": "https://hexagonmath.org/mcp"}}}`.
- **JSON API:** `https://hexagonmath.org/api/v1` (OpenAPI at `/api/v1/openapi.json`):
  `/works?q=&title=&author=&abstract=&tool=&msc=&subject=&tag=` (cursor paging),
  `/works/{id}`, `/works/{id}/source?path=`, `/api/bibtex/{id}`, arXiv-compatible Atom `/api/query`.
  Each work carries `authorshipMode` and `humanUnderstanding`.
- **RSS** per subject: `/feeds`.

## Deposit through the API (no browser)

A `submissions:write` bearer token is issued on `/account`; keep it in the OS keychain (`solo:secrets`), read it
into the request at run time, never print it. The flow, all under `/api/v1/submissions`:

1. `POST /api/v1/submissions` creates (or resumes) a draft; keep its `draftId`.
2. Upload the source zip: `POST /{draftId}/uploads` → `PUT /{draftId}/uploads/{uploadId}/parts/{n}` for each part →
   `POST /{draftId}/uploads/{uploadId}/complete` (checks contiguous parts and total bytes).
3. `POST /{draftId}/uploads/{uploadId}/expand` unpacks it; `POST .../entry-point` picks the one main `.tex`.
4. `POST /{draftId}/preview`, then read `GET /{draftId}/preview/check` (advisory static check) and
   `GET /{draftId}/preview/log`; open `GET /{draftId}/preview/pdf` and look at it before going on.
5. `PATCH /{draftId}` sets the metadata (title, abstract, authors, subjects/MSC, licence, AI provenance).
6. `POST /{draftId}/commit` reserves the permanent identifier and queues screening. Irreversible: it uses the day's
   deposit. A package found wrong before publication is cancelled with `POST /{draftId}/lifecycle`.

Exact request bodies: `/api/v1/openapi.json`. A revision of a published work goes through `POST /{draftId}/revise`.

## Lessons from real deposits

- **Bibliography inline.** The expand step has rejected a `.bbl` file (422); paste the `.bbl`
  contents in place of `\bibliography{...}` in the uploaded `main.tex`. Include every `\input`
  file; compile the exact zip once locally before uploading.
- **ASCII on the uploaded copy.** If the release PDF is already frozen, fix non-ASCII (a name
  with an umlaut in a generated table) in the package copy only, and say so in the journal.
- **Helper labels leak.** A form-file label such as "(the paper's abstract)" ends up in the public
  abstract unless the deposit script strips exactly that label. After commit, read the stored
  metadata back and compare title and abstract with the paper.
- **Corrections need the browser once.** `POST /{draftId}/corrections` pauses a committed,
  unpublished package (same id), but a token scoped to the submission API gets 403 on `revise`
  and 409 on `PATCH` until the author opens the revision on the site; after that the API can
  patch and commit again. Check metadata before commit; a correction costs a human step.
- **The author's declarations as a template.** The human-understanding level and the four
  confirmations are the author's own answers. When the author says to reuse earlier answers, keep
  them in one template file and copy from it, recording who said so and when; never infer them.

## Account (once per author)

1. Sign in with ORCID (Hexagon receives only the iD). The display name comes from ORCID.
2. Verify a contact email on `/account` (a link valid for 1 hour). Submissions are blocked
   until then. Use the address printed in the paper.
3. A new account may submit **one deposit per UTC day**; the limit grows later.

## Source

- **pdfLaTeX only**, TeX Live 2025. A project built with tectonic (XeTeX) usually works if it
  has no `fontspec`/`unicode-math` and no non-ASCII that pdfLaTeX cannot map. Check:
  `python3 -c "print({c for c in open('main.tex').read() if ord(c)>127})"`.
- One ZIP (main `.tex`, figures as PDF/PNG, `.bbl` or inline bibliography). Scripts and data
  may go in `anc/` (.py .json .csv .log …), posted as is. Lean or other formal code is not
  accepted: link it in the Formalization section instead.
- The form runs a private **compile preview** (20 a day): open its PDF before the final step.

## The form (fields worth preparing)

| Field | Notes |
|---|---|
| Three responsibilities | believe it correct, of interest, prior work cited in good faith |
| Title, abstract | plain text with `$…$` math; your TeX macros are not available. Same text as the paper |
| Author comments | public: say which other version it equals (Zenodo DOI, arXiv id) and where the code is |
| Primary subject, cross-lists | arXiv-style (math.CO, cs.DM, …) |
| MSC2020 | at least one five-character code, chosen from the autocomplete |
| Contributors | names as printed in the paper, in citation order; affiliation as in the paper |
| Text origin | primarily human / mix / primarily AI-generated |
| Human understanding | all / some / none of the parts checked and understood by a human. **The author answers this personally**; an agent never picks it for them |
| Provenance statement | how the work was produced: tools, what the human did, how claims are backed (code, data, independent reruns), reviews done |
| Tools used | system and tool (e.g. Anthropic → Claude Code), version free text |
| AI provenance files | optional prompts, transcripts, cost logs |
| License | CC BY 4.0 to match code/data; HEX NOAI forbids AI training |

After **Final submission** the page shows the id, the source SHA-256 and the processing
status (screening → compilation → moderation). Do not resubmit; corrections before first
publication go through *Pause and correct* and keep the same id.

## After acceptance

Add the record to the paper's README/CITATION, ORCID (works), Scholar (manual entry) and the
project's records, as in the *Every new work* table of `after-publication.md`.
