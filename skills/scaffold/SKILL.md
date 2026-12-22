---
name: solo-scaffold
description: Use when "scaffold project", "create new project", "start new app", "bootstrap project", "set up from PRD", or need project from PRD + stack template. Do NOT use for planning features (/plan) or PRD generation (/validate).
license: MIT
metadata:
  author: fortunto2
  version: "1.6.0"
  openclaw:
    emoji: "🏗️"
allowed-tools: Read, Grep, Bash, Glob, Write, Edit, AskUserQuestion, mcp__context7__resolve-library-id, mcp__context7__query-docs, mcp__solograph__kb_search, mcp__solograph__project_info, mcp__solograph__symbol_search
argument-hint: "[project-name] [stack-name]"
---

# /scaffold

Scaffold a complete project from PRD + stack template. Creates directory structure, configs, CLAUDE.md, git repo, and pushes to GitHub. Studies existing projects via SoloGraph for consistent patterns, uses Context7 for latest library versions.

## Steps

1. **Parse arguments** from `$ARGUMENTS` — extract `<project-name>` and `<stack-name>`.
   - If not provided or incomplete, use AskUserQuestion to ask for missing values.
   - Show available stacks from `templates/stacks/*.yaml` (source of truth).
     If MCP `project_info` available, also show detected stacks from active projects.
     List stack names with one-line descriptions from each YAML's `description` field.
   - Project name should be kebab-case.

2. **Load org defaults** from `~/.solo-factory/defaults.yaml`:
   - Read `org_domain` (e.g. `com.mycompany`), `apple_dev_team`, `github_org`, `projects_dir`
   - If file doesn't exist, ask via AskUserQuestion:
     - "What is your reverse-domain prefix for bundle IDs?" (e.g. `com.mycompany`)
     - "Apple Developer Team ID?" (optional, leave empty if no iOS)
   - Create `~/.solo-factory/defaults.yaml` with answers for future runs
   - Replace `<org_domain>`, `<apple_dev_team>`, `<github_org>` placeholders in all generated files

3. **Load stack + PRD + principles:**

   - Look for stack YAML: search for `stacks/<stack>.yaml` in plugin templates (via `kb_search` or Glob).
   - If stack YAML not found, use built-in knowledge of the stack (packages, structure, deploy).
   - Check if PRD exists: `docs/prd.md` or search current directory for `prd.md`
     - If not: generate a basic PRD template
   - Look for dev principles: search for `dev-principles.md` and `dev-principles-my.md` (personal extensions) or use built-in SOLID/DRY/KISS/TDD principles.

4. **Study existing projects via SoloGraph** (learn from your own codebase — critically):

   Before generating code, study active projects with the same stack. **Don't blindly copy** — existing projects may have legacy patterns or mistakes. Evaluate what's actually useful.

   a. **Find sibling projects** — use `project_info()` to list active projects, filter by matching stack.
      Example: for `ios-swift`, find existing projects with matching stack.

   b. **Architecture overview** — `project_info(name="<sibling>")` for each sibling.
      Gives: directory layers, key patterns (base classes, protocols, CRUD), top dependencies, files with the most definitions.

   c. **Search for reusable patterns** in the sibling — Grep/Glob under its path (from `project_info`), or symbol names across projects with `symbol_search("<words>")`:
      - Search for stack-specific patterns: "MVVM ViewModel", "SwiftData model", "AVFoundation recording"
      - Search for shared infrastructure: "Makefile", "project.yml", ".swiftlint.yml"
      - Search for services: "Service protocol", "actor service"

   d. **Check shared packages** — the `dependencies` in `project_info(name="<sibling>")`, and `project_info()` for what several projects already use.
      Collect package versions for reference (but verify with Context7 for latest).

   e. **Critically evaluate** what to adopt vs skip:
      - **Adopt:** consistent directory structure, Makefile targets, config patterns (.swiftlint.yml, project.yml)
      - **Adopt:** proven infrastructure patterns (actor services, protocol-based DIP)
      - **Skip if outdated:** old API patterns (ObservableObject → @Observable), deprecated deps
      - **Skip if overcomplicated:** unnecessary abstractions, patterns that don't fit the new project's needs
      - **Always prefer:** Context7 latest best practices over old project patterns when they conflict

   **Goal:** Generated code should feel consistent with your portfolio but use the **best available** patterns, not just the same old ones.
   Limit to 2-3 sibling projects to keep research focused.

5. **Context7 research** (latest library versions and best practices):
   - For each key package from the stack:
     - `mcp__context7__resolve-library-id` — find the Context7 library ID
     - `mcp__context7__query-docs` — query "latest version, project setup, recommended file structure, best practices"
   - Collect: current versions, recommended directory structure, configuration patterns, setup commands
   - Limit to the 3-4 most important packages to keep research focused

6. **Show plan + get confirmation** via AskUserQuestion:
   - Project path: `<projects_dir>/<name>` (from `defaults.yaml` or current directory)
   - Stack name and key packages with versions from Context7
   - Proposed directory structure
   - Confirm or adjust before creating files

7. **Create project directory:**
   ```bash
   mkdir -p <projects_dir>/<name>
   ```

8. **Create file structure** based on the stack. **SGR-first: always start with domain schemas/models before any logic or views.** Every project gets these common files:
   ```
   <projects_dir>/<name>/
   ├── CLAUDE.md          # AI-friendly project docs (map, not manual — see Harness Engineering)
   ├── Makefile           # Common commands (run, test, build, lint, deploy, integration)
   ├── README.md          # Human-friendly project docs
   ├── docs/
   │   ├── prd.md         # Copy of PRD
   │   ├── QUALITY_SCORE.md  # Domain quality grades (harness: garbage collection)
   │   └── ARCHITECTURE.md   # Module boundaries and dependency rules
   ├── cli/               # CLI utility — mirrors core business logic (CLI-First Testing principle)
   │   └── main.ts|py     # Deterministic pipeline entry point (no LLM required)
   ├── .claude/
   │   └── skills/        # Product-specific workflow skills
   │       └── dev/
   │           └── SKILL.md  # Dev workflow skill (run, test, deploy)
   └── .gitignore         # Stack-specific ignores
   ```

   **CLI-First Testing:** generate a `cli/` directory with a stub that imports core business logic from `lib/` (or equivalent). The CLI should run the main pipeline deterministically without requiring LLM, network, or UI. This enables `make integration` for pipeline verification. See `dev-principles.md` → "CLI-First Testing".

   ### `.claude/skills/dev/SKILL.md` — product dev workflow skill

   Generate a skill that teaches Claude how to work with THIS specific project. Structure:

   ```yaml
   ---
   name: <name>-dev
   description: Dev workflow for <Name> — run, test, build, deploy. Use when working on <Name> features, fixing bugs, or deploying changes. Do NOT use for other projects.
   license: MIT
   metadata:
     author: <github_org>
     version: "1.0.0"
   allowed-tools: Read, Grep, Glob, Bash, Write, Edit
   ---
   ```

   Body should include:
   - **Stack:** key packages, versions, where configs live
   - **Commands:** `make dev`, `make test`, `make build`, `make deploy` (from Makefile)
   - **Architecture:** directory structure, naming conventions, key patterns
   - **Testing:** how to run tests, where test files live, testing conventions
   - **Common tasks:** add a new page/screen, add an API endpoint, add a model

   This makes every scaffolded project immediately Claude-friendly — new sessions get project context via the skill.

   **MCP server** (optional): If PRD indicates a data/AI/developer product, also generate MCP server stub.
   See `templates/mcp-skills-bundle.md` for the full "MCP + Skills bundle" pattern and rules for when to generate MCP.

   Then add stack-specific files. See `references/stack-structures.md` for per-stack file listings (8 stacks: nextjs, ios, kotlin, cloudflare, astro-static, astro-hybrid, python-api, python-ml).

9. **Generate Makefile** — stack-adapted with: `help`, `dev`, `test`, `lint`, `format`, `build`, `clean`, `deploy` targets.
   - Add `integration` target if the project has a CLI or deterministic pipeline (stub with a comment if not yet implemented)
   - **ios-swift** must also include: `generate` (xcodegen), `archive` (xcodebuild archive), `open` (open .xcarchive for Distribute)
   - The Makefile is the **canonical command interface** — `/build` and `/review` use `make` targets instead of raw commands

10. **Generate CLAUDE.md** for the new project (~100 lines, map not manual):
   - Project overview (problem/solution from PRD)
   - Tech stack (packages + versions from Context7)
   - **Agent behavior defaults** (Karpathy principles):
     - Think before coding: state assumptions, ask when confused
     - Simplicity first: minimum code, no speculative abstractions
     - Surgical changes: touch only what's needed, match existing style
     - Goal-driven: transform instructions into verifiable success criteria
   - **Skills section:** list available `.claude/skills/` with descriptions
   - Directory structure
   - Common commands (reference `make help`)
   - **Quality Gate** (before completing any task):
     1. "Am I building bullshit?" — re-read the request
     2. "Is this code garbage?" — would a senior accept this?
     3. "How to make this amazing?" — what insight is everyone missing?
   - Architecture principles (ref dev-principles, don't inline)
   - **Don't section** (project-specific negative constraints)
   - **Drift section** (anti-patterns: scheduling vs doing, bullets vs code)
   - **MCP Integration section** (optional, if MCP tools available):
     Lists available MCP tools: `kb_search`, `session_search`, `symbol_search`, `project_info`

10a. **Design system: mandatory for any stack with a UI** (web, SwiftUI, Compose, Flutter; `rules/design.md`).
   Three pieces, created now, before the first screen:
   - `DESIGN.md` at the root in the DESIGN.md format (YAML tokens + rationale: colours by role
     (surface, fg, fg-muted, line, accent, ok/warn/bad), type scale, spacing, radii, components, do's and
     don'ts). If the org has a shared design kit (`design_kit` in `defaults.yaml`), depend on it instead
     and add this product's brand file to the kit; DESIGN.md then names the kit and the brand.
   - The tokens in code under the same role names: Tailwind 4 `@theme` semantic colours in the theme CSS
     (web), `Theme.swift` + a component gallery via `/solo:swiftui-design-system` (iOS/macOS).
   - A design gate that fails on literal colours, off-scale sizes and arbitrary values (web: the grep
     gate of `/solo:landing-gen` `references/anti-patterns.md` as a script; iOS: the guards of
     `/solo:swiftui-design-system`), run by `build` or `test` and declared in `.solo-verify` so the Stop
     gate runs it every turn. Prove it once: plant `p-[13px]` (or a literal `Color(red:)`), see it red.
   - CLAUDE.md gets one line: UI work reads `DESIGN.md` first, tokens only, a mockup before a visible change.

10b. **Structure sensor: every project, any stack** (`templates/principles/harness-engineering.md`, "a sensor,
   not a habit"). Every file has a named place, copied facts may only fall, ranked suspicions say where to look.
   ```bash
   cd <projects_dir>/<name> && mkdir -p scripts
   cp "${CLAUDE_PLUGIN_ROOT}/scripts/entropy.py" scripts/                    # same bytes as the plugin's
   cp "${CLAUDE_PLUGIN_ROOT}/templates/entropy-base.toml" scripts/           # the shared base
   python3 scripts/entropy.py --init        # scripts/entropy.toml: `extends` the base, one place per top name
   ```
   Then answer every `"?"` in `scripts/entropy.toml` from the stack you just laid out: who reads each folder
   (a build tool, a test runner, a person) and whose it is (engine, docs, tool, example, data, foreign);
   narrow each `**` to the folders the stack template names. Only this project's rules go there; the
   limits (150-line functions, 1000-line modules), required `CLAUDE.md`, banned secret kinds come from the base.
   Wire `python3 scripts/entropy.py --check` into the gates that already run, adding no command for the person:
   - `.solo-verify` holds ONE command run without a shell: alone, `python3 scripts/entropy.py --check`; with
     the design gate, `sh -c '<design gate> && python3 scripts/entropy.py --check'` (never `out=$(...)`).
   - pre-commit: a `repo: local` hook (`language: system`, `pass_filenames: false`, `always_run: true`) in
     `.pre-commit-config.yaml` if the stack uses pre-commit; otherwise `.githooks/pre-commit` with that line
     and `git config core.hooksPath .githooks` (husky/lefthook stacks: add the line to their hook).
   - CLAUDE.md gets one line: a new file or folder gets its place in `scripts/entropy.toml` first.
   Do not record a `[suspicions]` number: the candidate count is read by a weekly census, not the gate.

10c. **The number and the day it is read: every project.** A repo without them is never judged, so it is
   never stopped either. Create `docs/feedback/targets.json` with one term, the one that would prove the
   PRD's riskiest assumption:
   ```json
   {"terms": {"<term>": {"target": 0.0, "weight": 1, "means": "<who did what, out of whom>",
     "read": "<command that prints the number>", "read_on": "<YYYY-MM-DD, at most 30 days out>",
     "if_missed": "park"}}}
   ```
   `read` must run today, even if it prints 0: a number nobody can read yet is not a metric. CLAUDE.md gets
   one line: the term, its target, `read_on`, and that work past that day starts by reading it. If the user
   keeps a task registry, the reading is a dated item there; otherwise the line is the reminder.

11. **Generate README.md** — project name, description, prerequisites, setup, run/test/deploy.

12. **Generate .gitignore** — stack-specific patterns.

13. **Copy PRD to docs/:** Copy from knowledge base or generate in place.

14. **Git init + first commit:**
    ```bash
    cd <projects_dir>/<name>
    git init && git add . && git commit -m "Initial project scaffold

    Stack: <stack-name>
    Generated by /scaffold"
    ```

15. **Create GitHub private repo + push:**
    ```bash
    cd <projects_dir>/<name>
    gh repo create <name> --private --source=. --push
    ```

16. **Register project + add it to the code graph** (optional, if solograph is installed):
      ```
      solograph registry && solograph scan -p <name>
      ```
    The nightly refresh keeps it current after that.

17. **Output summary:**
    ```
    Project scaffolded!

      Path:   <projects_dir>/<name>
      GitHub: https://github.com/<user>/<name>
      Stack:  <stack-name>
      PRD:    docs/prd.md
      CLAUDE: configured
      Skills: .claude/skills/dev/ (project workflow)

    Next steps:
      cd <projects_dir>/<name>
      <install command>    # pnpm install / uv sync / etc.
      <run command>        # pnpm dev / uv run ... / etc.

    Then: /setup → /plan "First feature" → /build
    ```

## Verification

Before reporting "project scaffolded":
1. **Verify** all generated files exist (ls the directory tree).
2. **Run** the install command (`pnpm install`, `uv sync`, etc.) — must succeed.
3. **Run** the dev/build command if applicable — must not error.
4. **Verify** git init + first commit succeeded (`git log --oneline -1`).
5. **Verify** GitHub repo creation (`gh repo view` or check URL).
6. **Web projects:** the build output has `llms.txt` and `/.well-known/security.txt` (RFC 9116: Contact, Expires generated at build time, Policy pointing to a `/security` page that says plainly whether there is a bounty). The stack YAML's `agent_readiness` / `security_txt` says how for that stack.

7. **UI stacks:** `DESIGN.md`, the tokens in code and `.solo-verify` exist, and the gate went red on a
   planted literal and green without it. The SessionStart hook `design-check.sh` is silent in the new repo.
8. **Structure sensor:** `python3 scripts/entropy.py --check` and `--selftest` both exit 0, no `"?"` is left
   in `scripts/entropy.toml`, and `solo-verify` reports `declared=pass` (not skipped).

9. **Metric:** the `read` command in `docs/feedback/targets.json` runs and prints a number, and `read_on`
   is a real date within 30 days.

Never say "scaffold complete" without running the install and verifying it works.

## Common Issues

### Stack YAML not found
**Cause:** Stack template missing from `templates/stacks/` or not symlinked.
**Fix:** Skill uses built-in knowledge if template not found. To fix: ensure `solo-factory/templates/stacks/<stack>.yaml` exists.

### GitHub repo creation fails
**Cause:** `gh` CLI not authenticated or repo name already taken.
**Fix:** Run `gh auth login` first. If name taken, choose a different project name.

### Context7 queries fail
**Cause:** MCP server not running or Context7 rate limited.
**Fix:** Skill proceeds with stack YAML versions as fallback. Context7 enhances but is not required.

### org defaults missing
**Cause:** `~/.solo-factory/defaults.yaml` not created.
**Fix:** Run `/init` first for one-time setup, or skill will ask for bundle ID and team ID interactively.
