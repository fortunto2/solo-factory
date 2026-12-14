---
# Loads the first time a session reads source code or a project manifest, not in every session:
# the development card. The full text (examples, tables per stack) is
# templates/principles/dev-principles.md; open the named section when a point below is in play.
# Why: a "Ref:" line to a 41 KB file was opened in 0 of ~3,500 sessions (measured 2026-12-14);
# a rule that loads itself is read every time it matters.
paths:
  - "**/*.rs"
  - "**/*.py"
  - "**/*.swift"
  - "**/*.kt"
  - "**/*.ts"
  - "**/*.tsx"
  - "**/*.js"
  - "**/*.sh"
  - "**/Cargo.toml"
  - "**/pyproject.toml"
  - "**/package.json"
  - "**/Package.swift"
  - "**/build.gradle*"
---

# Development card (details: `templates/principles/dev-principles.md`, section in brackets)

**Errors** [Error Handling]
- Fail fast: check invariants before the work starts; never swallow an error to keep going.
- Validate at boundaries only: user input, external API responses, files from outside (pydantic / zod /
  serde types). Inside, trust the types.
- Friendly message at the UI or API edge; inside, crash with a clear trace.
- Every public form that stores data or makes us send email has a captcha (Turnstile) verified on the
  server, a honeypot, and a cap per address and per hour on what it sends. A door that can't run a
  captcha (no-JS, API, agent) gets a per-network hourly limit instead. A server that forwards to a
  service skipping that service's own captcha owes its own. Default on, never added after an attack.
  A build gate enforces it: server code that sends mail without the server-side check fails the build,
  unless a line in the file names the reason it needs none.

**Privacy and offline** [Privacy-First]
- Private data stays local (SQLite / SwiftData), not a hosted database.
- No network call after a model download where it can be avoided; the app works offline.
- The user can export and delete everything that is theirs.

**Strings** [Internationalization]
- English first; no hardcoded UI string from day one, every string through a key kept in one place
  (String Catalog, `messages/en.json`, `strings.xml`); plural forms through the library, not `if n == 1`.

**Shape** [SOLID, Clean Architecture] (the rest of shape is in the user's global rules)
- One reason to change per module; a port (interface) at every IO edge, so the core runs without the network.

**Project** [Project Documentation, Code Quality Tools]
- Every project has README.md (humans), CLAUDE.md (agents) and docs/prd.md (why).
- pre-commit with the stack's linter, formatter and type checker; autofix on.

**Background work** [Background Jobs and Pipelines]
- Start with cron (or a Workers cron trigger); a workflow engine only when fan-out and retries need it.

**Done means observed** [Lessons: Receipts are not state]
- After an action read the state it should have changed; exit 0, "ok" and a commit hash are receipts, not state.
- A new check proves it can fail: run it once on a known-bad case before trusting its green.
- A number that drives a decision is checked against a second source or a known answer first.

**Agents** [Parallel Agents]
- Another model's findings are checked before they become tasks.

**When starting something new** (a feature, a crate, a service): name its bounded context and terms,
its schema, its CLI entry point and the test seam before the first file of code; one commit per coherent step.
