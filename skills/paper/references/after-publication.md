# After publication: identity, indexing, venues, evidence

A DOI that nobody can find, attribute or cite does little. Run this once per author, then the
short loop for every new work. Measured on a real run (two math results, Dec 2026); the
traps listed are the ones that cost time.

## Once per author

1. **ORCID** (orcid.org/register). The human registers: captcha and terms are theirs.
   Then: verify the email from the ORCID message, add a biography, keywords, websites.
   Default visibility "Everyone". Put the iD in every CITATION.cff (`orcid:` under the
   author) and in the paper header.
2. **Google Scholar profile** (scholar.google.com/citations). Verify an email on your own
   domain (shows "Verified email at …"). Set *article updates* to "send me an email to
   review", never auto-add: namesakes get merged otherwise. Turn on alerts for new
   citations. Scholar blocks automation by IP ("Sorry… automated queries"): open it by hand.
3. **OpenReview** (openreview.net/signup), needed to review or submit at ICLR / NeurIPS /
   ICML workshops and TMLR. Without an institutional email the profile is moderated by hand,
   up to ~2 weeks: position "Independent Researcher" (domain is locked to
   independent-researcher.org), add a second history line with your company domain, add
   Scholar/ORCID links. Register once; duplicates are a problem. Register well before
   a deadline (ICML asks for it ~6 weeks ahead).
4. **One private index** of IDs, logins, outputs and whom you contacted. Keep it outside
   the public repo.

## Every new work

| Step | How | Trap |
|---|---|---|
| Zenodo DOI | Zenodo → GitHub → toggle the repo → GitHub release | A repo created after the last sync is not listed: press *Sync now*. The concept DOI ("all versions") is the one to cite |
| CITATION.cff | `cff-version: 1.2.0`, `version:` is yours | A version-bump script that seds `1.2.0` also changes `cff-version`; validate with `uvx cffconvert --validate` |
| ORCID | Works → Add → *Add work with a DOI* | DataCite fills title, authors, abstract. Zenodo marks it "Software"; change to Preprint if it is a paper |
| Scholar | *+* → *Add article manually* (title, authors, venue "Zenodo, doi:…", URL) | Scholar indexes Zenodo slowly or never; manual entry is normal |
| Software Heritage | `curl -X POST https://archive.softwareheritage.org/api/1/origin/save/git/url/<repo-url>/` | Gives a permanent SWHID for the code, independent of GitHub |
| OpenAlex / Semantic Scholar | Automatic from the DOI within days | Claim the Semantic Scholar author page when it appears |
| Paper header | ORCID URL, code DOI | Rebuild and check the PDF text contains them |
| Counted links | Every link you place outside (a PR, a post, an email, a README badge) goes through your own domain with a channel tag: a page that runs your counter, or a redirect `/go/<slug>?src=<channel>` that logs the click and 302s to a URL from an allow-list. One tag per channel | Zenodo shows only totals and GitHub traffic shows referrers for 14 days; untagged, "who read it and from where" is unanswerable later. Never tag a DOI inside a reference list: citation indexes read the bare DOI |
| Citation watch | DataCite `api.datacite.org/dois/<doi>` (citationCount), OpenAlex `api.openalex.org/works/doi:<doi>` (cited_by_count); Scholar and Semantic Scholar once on arXiv | Your own records that reference each other count as citations: open the citing list before reporting a number. Cite the concept DOI so counts do not split across versions |

## Venues and endorsement

- **No arXiv endorser yet, mathematics or theoretical CS → Hexagon** the same day (ORCID
  sign-in, no endorsement, honest AI declaration): `hexagon.md`. It is a preprint, not a review.
- **No arXiv endorser yet → submit to a journal directly.** Journals need no endorsement;
  an accepted paper also makes arXiv easier. Do not wait on endorsers for weeks.
- **TMLR** (rolling, on OpenReview) counts as an "accepted paper" for ICML/NeurIPS reviewer
  eligibility; workshop papers do not. A good first ML venue for an independent author.
- **Workshops** (MATH-AI, AI4Math, …) take self-nominated reviewers without a degree
  requirement; their calls open a few months before the workshop. Watch and sign up.

## Outreach

- **One email per person.** No follow-up spam, no correction email for a small error:
  fix the paper or README the email links to. A busy academic forgives a typo, not a
  second message.
- Write the email from the address that will be on the paper. Quote the earlier message
  in a follow-up rather than restating it.
- **Priority is held by the DOI date**, not by keeping the work private. Sending a paper to
  someone does not lose authorship.

## Claims hygiene

- Before writing "smallest known", "first", "record": search again on the day of
  publishing. Others move: a 30-point example replaced our "65" within a week.
- **Search every branch, not the default one.** Rivals' results sit for weeks on unmerged
  branches, in ledgers and journals inside their repos, and in open PRs. List branches
  (`gh api repos/<o>/<r>/branches`), grep their commit messages and ledgers, and keep a
  watcher on the known groups that reports new commits on any branch.
- **A correction reaches every copy.** When a claim changes (credit, scope, "proved" to
  "checked"), fix it everywhere it was published in one pass: paper, README, CITATION.cff,
  release titles and notes, the archive record's title and description (a new version if
  the files are frozen), PRs and pages of others that quote you. A cold reviewer finds the
  stale copy you forgot; list them in the brief.
- Keep a dated list of every fact asserted about the author (bio, roles, past papers) and
  check each against a source before it goes into a profile.

## Evidence (grants, visas, hiring)

What counts is independent use: someone citing, reproducing or building on the work, an
entry in a curated table, a merged PR in a known project. Capture each with a dated full-page
screenshot plus the source PDF, and one index file mapping claim → proof → link.
Preprints are weak as "scholarly articles"; a peer-reviewed paper is the strong form.
Reviewing for a venue is evidence of judging others' work.
