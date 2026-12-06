# Design: UI work in a project that has a design system

A project has one when it has a `DESIGN.md`, a design-tokens file, or a shared kit it imports
(its CLAUDE.md names it). Then, for any change people will see:

- **Read before drawing**: the project's `DESIGN.md` and the kit's (and its agents file, if it has
  one). Reuse a component or utility the kit has before writing one.
- **Tokens only**: semantic colour names and the scale's steps. No hex, no framework palette colour
  (`text-zinc-500`), no size between steps, no arbitrary value. A value the system lacks goes into
  the system (theme, brand file, component), never into one page.
- **The brand lives in one file** the surfaces import; a brand value retyped in a site is a second
  truth that drifts.
- **A visible change is a mockup first** (in the design tool the project names), drawn from the
  system's own classes, approved by the human; code follows it. A refactor that renders the same is
  measured instead (computed styles or screenshots before and after), not eyeballed.
- **One canvas per project** in the design tool, its folder: one artboard per page, titled with its
  route; the system installed in it. Its link sits in CLAUDE.md as `design-canvas: <url>`. A new page is
  an artboard there first (`design_edit.py` says so, once a session, when a new page file appears); a page
  removed from the code loses its artboard; when the system is republished, the canvas's copy of it is
  refreshed too. No one-off canvas per task: they scatter and go stale.
- **The gate is the sensor**: the project's design gate runs in its build or tests and in
  `.solo-verify`, so the Stop gate runs it every turn. Red means fix the markup; an exception is a
  `design-gate: allow` with its reason on the line, never a loosened rule.

**Mandatory for every project with a UI**, new or old: a `DESIGN.md` (tokens + rationale; a site on a
shared kit points at the kit and its brand file), the tokens in code (theme CSS, a `Theme.swift`), and
a design gate that the build or tests run and `.solo-verify` declares. `/scaffold` creates all three;
in an old project the hook `design_edit.py` warns `NO DESIGN SYSTEM` or `NO DESIGN GATE` on the first UI edit
of a session (nothing in a session without UI work), and the agent creates what is missing before its next UI change, saying so to the user.
No UI of its own (a library, a backend with an admin page, a finished demo): one line in CLAUDE.md,
`design-check: skip — <reason>`. Forks and other people's repositories are skipped without it.
