---
name: solo-deep-research
description: Deep research on any question from independent angles in parallel (as many as it decomposes into), every claim tied to a source, contradictions checked, report written from the notes by a separate agent. Use when "deep research", "дип ресерч", "глубокое исследование", "разберись глубоко", "parallel research", "research it from several angles", or a decision rests on facts one quick search will not settle. Do NOT use for a quick idea scan (use /research), idea scoring and PRD (use /validate), or handing coding tasks to worker agents (that is the swarm tool, not research).
license: MIT
metadata:
  author: fortunto2
  version: "2.1.0"
  openclaw:
    emoji: "🔬"
allowed-tools: Read, Grep, Glob, Bash, Agent, WebSearch, WebFetch, Write, mcp__searxng__web_search, mcp__searxng__web_extract, mcp__solograph__kb_search, mcp__solograph__project_info, mcp__solograph__symbol_search, mcp__solograph__session_search
argument-hint: "[question, idea or topic]"
---

# /deep-research

Research "$ARGUMENTS" deeply: split the question into independent angles, one researcher per
angle, each claim with its source, a check of the claims against each other, then a report
written by a separate agent from the notes alone.

Use it when being wrong is expensive: a market to enter, a tool to bet on, a legal or
financial fact, a technical choice. For a first look at an idea, `/research` is cheaper.

You are the coordinator. You decompose, brief, check and deliver. You do not search or read
raw pages yourself (that is what fills your context with noise); the one exception is opening
the source of a claim the conclusion rests on, in step 5.

## 1. Before searching

- **What is already known.** If MCP `kb_search` is available, search the local knowledge base
  first; if `session_search` is available, check whether this was researched before. Start from
  what exists and say what it already answers.
- **The question, sharpened.** Write the one question the answer must settle and what would
  change the decision. A vague topic becomes 3-5 concrete key questions. Ask the user only
  when an ambiguity (a term, a region, which of two companies) would change the research.
- **A title and a folder.** Pick a 3-6 word title; notes go in `research_notes/<title>/`, the
  report in `reports/<title>.md` (under `docs/` when inside a project). A follow-up gets its own
  title ("... 2" or what it adds), builds on the earlier notes and never writes into their folder.

## 2. Decompose, then size the team

Split into angles that do not overlap and together cover the question. The count follows the
split, not a habit:

| Researchers | When |
|---|---|
| 1 | one factual question, nothing to split |
| 3 | a focused topic with a few natural angles |
| 4-5 | distinct facets, or several independent entities, regions or domains |
| 6+ | a large set to cover systematically (one researcher per cluster) |

Default angles: an idea is market, users, tech; a tool is capability, cost and limits, what
users report; a fact is primary sources, secondary reporting, counter-evidence. Add an
adversarial angle (the best case against) when the decision is expensive.

## 3. Researchers in parallel

Spawn them with the Agent tool in one message so they run at once. Each brief carries: its
narrow topic, the key questions, what is already known, the bounds from the user's question
(dates, region), what the angle must NOT cover, suggested source types, and the output path.
Tell each to read `references/researcher.md` first: it holds the note format and the tool-call
budget. Plain subagents are enough; the researchers never need to talk to each other.

**Source rules for every researcher:**
- Each claim carries a link to where it was read, and the source's date.
- Prefer primary sources: vendor docs and pricing page, the filing, the paper, the statute,
  the repo. A blog quoting them is a pointer to the primary, not a source.
- Numbers keep their unit, date and scope ("$4.2B global TAM 2025, per X", not "a big market").
- Not found is a finding: say what was searched and that it came back empty.
- No source, no claim. A guess is labelled as a guess.

**Search backends**, in this order where available: WebSearch (built in), MCP `web_search`
(engine routing, `site:` filters, fallback), MCP `web_extract` or WebFetch to read a page in
full. Targeted: `site:reddit.com`, `site:news.ycombinator.com`, `site:github.com`, official docs.
For papers use the scholarly APIs from code (see `/paper`, `references/citations.md`).

## 4. One gap round, at most

Read only the researchers' summaries and Gaps sections. If a hole would make the answer
wrong or useless, run one more round of researchers on exactly that hole. Never a second
extra round: say what stays open instead.

## 5. Check before concluding

- Lines up the lists: where angles agree, where they contradict, what only one saw.
- Opens the source of every claim the conclusion rests on and confirms it says that, with the
  date. A claim whose source does not hold it is struck from the notes and named as dropped.
- Resolves contradictions by the better source (primary over secondary, newer over older) or
  leaves them open and says so.
- Separates what is verified from what is reported and from what is inferred.

## 6. Report by a separate writer

Spawn one writer subagent that reads only the notes folder (plus earlier report and notes
for a follow-up) and follows `references/report-writer.md`. It does no research and drops any
claim whose note has no URL. Output: `reports/<title>.md`; for an idea inside a project,
`docs/research.md` in the format from `/research`. Then give the user a 3-5 sentence summary
and the path. The report holds: answer first with how sure, findings by angle with links and
dates, contradictions and open questions with what would settle them, and the verdict (idea:
GO / NO-GO / PIVOT and next step `/validate <idea>`; otherwise the recommendation and what it
depends on).

## Common issues

### The angles return the same links
**Cause:** the angles overlap or the briefs are generic.
**Fix:** make each brief name what the angle must NOT cover, and give each its own search terms.

### Web search returns little
**Cause:** only the built-in search is available.
**Fix:** WebSearch still works. For richer results with engine routing (Reddit, GitHub, YouTube),
set up [SearXNG](https://github.com/fortunto2/searxng-docker-tavily-adapter) (self-hosted, free)
and the solograph MCP.

### A finding cannot be traced back
**Cause:** a researcher summarised without keeping the URL.
**Fix:** the claim does not go into the answer. Ask that researcher for the source or drop it.
