# Writing style and claim strength

Sources are listed in NOTES.md. Everything here is a rule the agent applies while drafting
and again in the last prose pass.

## One claim, three pillars

State the contribution in one sentence before drafting. By the end of the introduction the
reader knows:

- **What**: one to three specific, falsifiable claims. "We study X" is not a claim.
- **Why believe it**: evidence that separates your explanation from the alternatives, with
  baselines honestly tuned and controls shown.
- **So what**: why a reader outside the subfield should care.

If a paragraph does not serve the claim, cut it or move it to an appendix.

## Time budget

Give the abstract, the introduction and the figures each as much time as everything else
combined. Reviewers and readers go title, abstract, introduction, figures, and only then
maybe the rest.

## Abstract: five sentences

1. What you achieved ("We prove", "We measure", "We show").
2. Why it is hard or why it matters.
3. How, with the keywords a specialist would search for.
4. What evidence supports it, with the scope (what data, which method, which period).
5. The most remarkable number, with its scope.

Delete a first sentence that could open any paper in the field. Start with the contribution.
Every number in the abstract appears in the body with the same value and scope.

## Introduction

Under 1.5 pages. Problem and why now, what makes it hard, your approach, 2 to 4
contribution bullets (one or two lines each, specific, checkable), a preview of the
strongest numbers, and the paper outline only if the venue likes it. Methods start by
page 2 or 3. Bad bullets: "we study", "we provide extensive experiments".

## Sentences

- One idea per sentence, one message per paragraph, stated in its first sentence.
- Old information first, new information last: the end of a sentence carries the stress.
  "When using attention, accuracy rises by 15%" beats "accuracy rises by 15% when using attention".
- Keep subject and verb close. Put the action in the verb ("we analyzed", not "we performed an analysis").
- Active voice, with the actor named. Avoid bare "this", "it", "these": write "this result".
- Use one word per concept for the whole paper (model/network, sample/instance). Define a
  term before its first use and use that term afterwards.
- Replace vague words with numbers: "faster" becomes "3x faster", "large" becomes "1B parameters".
- Cut intensifiers and hedges that carry no information: very, quite, basically,
  essentially, actually. Hedge only where the uncertainty is real, and then say what it is.
- Avoid words that signal stapling ("combine", "extend") when the contribution is a new
  method. Say what the method does.
- Reverse outline each section: write the thesis, then each paragraph's topic sentence,
  then check that every paragraph maps to the thesis. Remove or fix what does not map.

## Claim strength (the evidence ladder)

| What you have | How to write it |
|---|---|
| Measured on your data, method stated | "We measure X = 12.3% (method A, 2026-11 scan)" |
| Extrapolated or modelled | "Our estimate puts X near 40%; this is not demonstrated" |
| Believed new after a search | "To our knowledge, the first ..." with the search date and sources |
| Someone else reported it | "As reported by <source>" and cite the primary document, not the press |
| Caused by Y | Only with a control or intervention; otherwise "is associated with" |
| Holds generally | Only for what you tested; name the tested range |

Words to audit with grep before submission: first, only, all, never, always, novel,
state-of-the-art, record, proves, shows (vs suggests), significantly (use only with a
test), "up to".

## Scope of every count

Each number carries: which records, which method, which period or version. A table
header or caption says it once; the text repeats it when the number is quoted away from
the table. When two numbers look comparable but cover different records, say so
explicitly. Subcounts add to the total, or the text names the remainder.

## Do not break your own rules

When the paper states a convention ("we omit ranks", "names are anonymised", "all
percentages are of scanned domains"), grep the PDF text for violations before submission.
Check abbreviations are defined at first use and that the title, abstract and conclusion
use the same wording for the headline claim.

## Side measurements

An optimisation attempt, a failed variant or a tangent gets two or three sentences in
the main text, or an appendix. A full page is reserved for what changes the main result.
Negative results that justify a design choice stay short and quantified.

## Limitations and disclosure

A short limitations paragraph: what the data does not cover, what the method can miss,
what would falsify the claim. State computer assistance and AI use plainly, with what
was done by whom.

## Mathematics

State assumptions before the theorem. Give an intuitive sentence next to each proof.
Define symbols at first use, one notation per object, and a notation table when there are
more than a dozen symbols.

## Tables (prose side)

`booktabs` rules only, no vertical lines. Right-align numbers, one precision per column,
arrows for direction of "better" when comparing methods, best value bold. Header cells
never wrap mid-word. A table that exists to give exact values needs the scope in its
caption. Figure rules are in `figures.md`.
