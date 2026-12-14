# Universal Development Principles

Principles applied to EVERY project regardless of stack. Injected into PRDs during generation.

---

## SOLID

### Single Responsibility Principle (SRP)
One class/module — one reason to change.
```
# Bad: UserService does auth + profile + email
# Good: AuthService, ProfileService, EmailService
```

### Open/Closed Principle (OCP)
Open for extension, closed for modification. New behavior through composition, not editing existing code.

### Liskov Substitution Principle (LSP)
Subtypes must be interchangeable with base types without breaking the contract.

### Interface Segregation Principle (ISP)
Many specific interfaces are better than one universal. Client should not depend on methods it doesn't use.

### Dependency Inversion Principle (DIP)
Dependencies point toward abstractions, not implementations. High-level modules don't depend on low-level ones.

---

## DRY — Don't Repeat Yourself

Every piece of knowledge should have a single, unambiguous representation in the system.

**But:** 3 similar lines of code are better than a premature abstraction. Duplicate until you see a pattern (Rule of Three).

---

## KISS — Keep It Simple, Stupid

- Minimum complexity for the current task
- Don't design for hypothetical future requirements
- Simple solution that works > elegant solution that's hard to maintain

---

## TDD — Test-Driven Development

**When to use:**
- Business logic and validation
- Complex calculations
- Edge cases and error handling
- API contracts

**When NOT to use:**
- UI layout/styling (visual tests are cheaper)
- One-off scripts
- Early-stage prototypes (tests after validation)

**Who owns the test decides the cycle.**
- *A human or a spec owns it* (you wrote it, reviewed the failing test, or it comes from acceptance examples or a contract written before the code): Red -> Green -> Refactor. The red step proves something because someone checked why it failed.
- *The agent owns it*: no red-green ritual. Design first (data model, edge cases, contracts), then code and tests together at the agreed seams, then measure the suite with mutation testing. In Böckeler's eval ([TDD inside the agent loop](https://martinfowler.com/articles/exploring-gen-ai/tdd-in-the-agent-loop.html), martinfowler.com, Aug 2026) agent-run TDD cost 2.96x to 8.5x the tokens, mutation scores were no better, the no-TDD solutions ranked higher on design, and agents skipped or faked the red step.

**Agree the seam before the first test.** A seam is the public interface the test observes. Name the seams under test and confirm them — no test at an unconfirmed seam. You can't test everything; agreeing seams up front is how effort lands on critical paths instead of every edge case.

**Vertical slices, not horizontal.** One test → one implementation → repeat. Writing all tests first then all implementation verifies *imagined* behaviour and locks in a test structure before you understand the implementation.

Full reference — the four lying tests (implementation-coupled, side-channel, tautological, insensitive) with examples: `skills/build/references/tdd-seams.md`.

---

## CLI-First Testing

Every project should have a **CLI utility** that mirrors the core business logic without UI.

**Why:**
- **Integration testing** — verifies full pipeline end-to-end without browser/simulator
- **Debugging** — CLI is faster to launch, simpler to debug than UI
- **Pipeline-friendly** — CI/CD can run `make integration` without headless browser
- **Separation of concerns** — if logic works through CLI, it doesn't depend on UI framework

**Pattern:**
```
lib/pipeline/       # Business logic (pure functions, no UI)
cli/main.ts         # CLI wrapper — calls the same functions as UI
app/                # UI — calls the same functions from lib/pipeline/
Makefile            # make integration — runs CLI with test data
```

**Rules:**
- CLI uses **the same modules** as UI (DRY — one implementation, two entry points)
- CLI must work **without LLM / without network** (deterministic fallback)
- `make integration` — mandatory Makefile target, runs CLI smoke test
- `/solo:scaffold` generates CLI stub, `/solo:build` uses `make integration` after pipeline tasks

---

## DDD — Domain-Driven Design

### Bounded Contexts
Each domain has its own language and boundaries. User in auth context != User in billing context.

### Aggregates
A group of related objects that change atomically. One aggregate root — one entry point.

### Ubiquitous Language
Code speaks the language of the business. Not `processItem()`, but `validateOrder()`.

---

## Clean Architecture

```
[Entities] <- [Use Cases] <- [Adapters] <- [Frameworks]
```

- Dependencies point inward (toward business logic)
- Framework is an implementation detail, not the center of architecture
- Business logic doesn't know about DB, UI, HTTP

---

## Project Documentation

Every project must have three documentation files at root.

### Required Files

| File | Audience | Contents |
|------|----------|----------|
| **README.md** | Humans | Description, setup, run, test, deploy, tech stack |
| **CLAUDE.md** | AI agents | Architecture, commands, structure, Do/Don't, stack with versions |
| **docs/prd.md** | Everyone | Problem, solution, features, metrics, timeline |

`CLAUDE.md` is the agent instructions file. The agent reads it first. Contains everything for AI to work autonomously: structure, commands, architectural decisions, constraints.

### AI-NOTE / AI-TODO / AI-ASK Comments (Long-Term Agent Memory)

Single-line comments with an `AI-` prefix — a memory layer right in the code. AI agents grep for them before working on a file.

| Prefix | Purpose | Who writes |
|--------|---------|-----------|
| `AI-NOTE` | Context, complex logic explanation | AI or human |
| `AI-TODO` | Task for next session | AI |
| `AI-ASK` | Question from AI to human | AI |

**Rules:**
- Single-line comments only (not block)
- Always in English (grepable)
- AI must search for `AI-` in a file before working on it
- `AI-ASK` after human answers -> rewrite as `AI-NOTE`
- `AI-TODO` after completion -> delete
- Don't overuse: max 2-3 per file, only where context is truly needed

**Examples:**

```typescript
// AI-NOTE: OSC sequence parsing splits across WebSocket chunks, handle partial sequences
// AI-TODO: Extract login overlay logic into separate module
// AI-ASK: Should we add timeout for incomplete OSC sequences?
```

```swift
// AI-NOTE: MLX model loads async on first inference, ~4GB download
// AI-TODO: Add structured JSON parsing for LLM response instead of placeholder
```

```python
# AI-NOTE: Embedding backend switch triggers full collection rebuild
# AI-ASK: Should we support incremental reindex on backend change?
```

### Two-Step Development (Implementation Plan)

For complex features — a two-step process:
1. **Plan** — AI explores codebase, writes implementation plan (markdown), gets approval
2. **Execute** — AI implements per plan, leaving `AI-NOTE` on complex areas

This stabilizes AI work on complex tasks: the plan captures context, and AICODE comments preserve it between sessions.

### Continuous Documentation (Tech Debt Discipline)

After EVERY completed task, the agent must check and update documentation. This isn't a separate step — it's part of the definition of "done".

**Checklist after every task:**

| What to check | When to update |
|---------------|----------------|
| `CLAUDE.md` | Added skill, command, stack, phase, MCP tool, key file |
| `README.md` | Changed public API, setup, project description |
| `docs/workflow.md` | Changed TDD policy, commit strategy, workflow |
| `docs/prd.md` | Changed features, metrics, scope |
| `AI-TODO` in touched files | Completed -> delete, new -> add |
| `AI-NOTE` on complex logic | Wrote non-obvious code -> annotate |
| Dead code | Remove unused imports, files, exports |
| Linter + tests | Always — task not done with failing lint/tests |

**Principle:** documentation that doesn't update with code is tech debt. Better to update now in 2 minutes than debug later for an hour.

---

## Privacy-First (from Manifesto)

- **All data local** — SQLite/SwiftData, not Firebase/Supabase for private data
- **No external API calls** after model download (where possible)
- **User controls everything** — export, delete, own their data
- **Offline-first** — app works without internet

---

## Internationalization (i18n)

All projects are multilingual by default. UI and content — English first, then localize.

### Principles

- **English first** — all UI, strings, errors written in EN. Localization added later
- **No hardcoded strings in UI** — all strings through i18n keys from day one
- **Single source of truth** — keys stored in one place (JSON/Localizable)
- **Pluralization** — account for plural forms across languages

### i18n by Stack

| Stack | Library | String Format |
|-------|---------|--------------|
| **Next.js / Web** | `next-intl` | JSON (`messages/en.json`, `messages/ru.json`) |
| **Astro** | `@astrojs/i18n` or `paraglide-js` | JSON |
| **iOS Swift** | `String Catalog` (Xcode 16) | `.xcstrings` (native) |
| **Kotlin Android** | Android Resources | `res/values/strings.xml`, `res/values-ru/strings.xml` |
| **Python** (API / ML) | `gettext` or simple dict | `.po` / `.json` |
| **Cloudflare Workers** | `@formatjs/intl` or simple JSON | JSON |

---

## Shared Infrastructure

### Auth

Shared auth across all apps using Supabase Auth:

- **Backend:** Supabase Auth (Google Sign-In, RLS)
- **iOS:** Swift Package
- **Android:** Kotlin module
- **Web:** React provider + SignInButton
- **Realtime:** Supabase Realtime (presence, change subscriptions)

Don't write your own auth — use a shared module.

### Payments

| Platform | Solution |
|----------|----------|
| **Web** | Stripe (Checkout Session + Customer Portal + Webhooks) |
| **iOS** | StoreKit 2 |
| **Android** | Google Play Billing |

### Email — Resend + React Email

Transactional and broadcast email for web projects. [Docs](https://resend.com/docs/llms-full.txt)

- `resend` (Node.js SDK) + `react-email` (templates as React components)
- Auth: Bearer token (`RESEND_API_KEY=re_...`), store in `sst secret set` / env
- Monorepo: `@repo/email` package for templates and send utility

**Sending:**
```typescript
import { Resend } from 'resend';
import { WelcomeEmail } from '@repo/email/templates/welcome';

const resend = new Resend(process.env.RESEND_API_KEY);

await resend.emails.send({
  from: 'App <hello@app.com>',
  to: user.email,
  subject: 'Welcome',
  react: <WelcomeEmail name={user.name} />,
});
```

**Broadcast (marketing):**
- Contacts: `resend.contacts.create({ email, audienceId })`
- Sends: `resend.broadcasts.create({ audienceId, from, subject, html })`
- Personalization: `{{{FIRST_NAME|there}}}` in template
- Unsubscribe: add `{{{RESEND_UNSUBSCRIBE_URL}}}` in HTML

**Webhook (delivery tracking):**
- Endpoint: `app/api/email/webhook/route.ts`
- Events: `email.sent`, `email.delivered`, `email.bounced`, `email.complained`
- Verify signature via `svix` (Resend uses Svix)

**Rules:**
- One domain per Resend — verify DNS (DKIM, SPF, DMARC)
- React Email for templates (JSX → HTML), not raw HTML
- `text` auto-generated from HTML, no need to set explicitly
- Dev: Resend provides test domain `onboarding@resend.dev`

### Validation

| Stack | Library | Pattern |
|-------|---------|---------|
| **Web (TS)** | `zod` | Schema -> infer type, form + API validation |
| **Python** | `pydantic` | BaseModel, Field, validators |
| **Swift** | Codable + custom validation | Protocol-based |
| **Kotlin** | kotlinx.serialization | Data class + validation |

---

## Infrastructure & DevOps

### Two Tools, No More

| Project Type | Tool | Providers |
|-------------|------|-----------|
| **Web / Serverless** (Next.js, Astro, CF Workers) | **SST** (`sst.config.ts`) | Cloudflare Pages/Workers, AWS Lambda |
| **Python backends / VPS / Docker** | **Pulumi** (Python, `infra/__main__.py`) | Hetzner VPS, AWS |
| **MVP / prototype** | **Cloudflare Workers** or **SST** | Cloudflare Pages/Workers |
| **Mobile** | Native stores | App Store, Play Store |

### Principles

- **Serverless by default.** VPS only for persistent process, GPU, or when serverless is more expensive
- **Infrastructure in the repo.** `sst.config.ts` or `infra/` — no external playbooks
- **Provider per task.** Cloudflare for edge + MVP, Hetzner for cheap VPS (Fly.io only if Docker-in-cloud needed)

### CI/CD — GitHub Actions Everywhere

```yaml
# SST projects
- run: npx sst deploy --stage ${{ github.ref == 'refs/heads/main' && 'prod' || 'dev' }}

# Pulumi projects
- run: pulumi up --yes --stack ${{ github.ref == 'refs/heads/main' && 'prod' || 'dev' }}
```

### DNS — Always Cloudflare

All domains through Cloudflare. SSL, CDN, DDoS protection — out of the box.

### Cloudflare Tunnel — Expose Services Without Open Ports

Instead of Traefik/nginx reverse proxy, opening firewall ports, and manual SSL certs — use a `cloudflared` tunnel in docker-compose. The tunnel connects outbound to Cloudflare edge, no open ports needed.

**When:** any backend/API on VPS or local machine that needs internet exposure.

**Why better than Traefik/nginx:** zero open ports, automatic SSL, no firewall rules, no DNS propagation wait, works behind NAT.

**Setup:**
```bash
cloudflared tunnel create <name>                    # Create tunnel (saves credentials.json)
cloudflared tunnel route dns <name> api.example.com # Bind subdomain
```

**docker-compose:**
```yaml
  tunnel:
    image: cloudflare/cloudflared:latest
    restart: always
    command: tunnel --no-autoupdate run
    volumes:
      - ./cloudflared-config.yml:/etc/cloudflared/config.yml:ro
      - /path/to/credentials.json:/etc/cloudflared/credentials.json:ro
    depends_on:
      service:
        condition: service_healthy
```

**cloudflared-config.yml:**
```yaml
tunnel: <tunnel-id>
credentials-file: /etc/cloudflared/credentials.json
ingress:
  - hostname: api.example.com
    service: http://service-name:port
  - service: http_status:404
```

**Requirements:** domain must be on Cloudflare DNS. Never commit credentials.json to git.

### Secrets

- SST: `sst secret set`
- Pulumi: `pulumi config set --secret`
- No `.env` files in git

### Monitoring

- **[superduper-analytics](https://github.com/fortunto2/superduper-analytics)** for usage, all projects: a self-hosted event counter on Cloudflare, one schema for web and apps. Web: one `sda.js` tag, no cookie, no banner. iOS/macOS: the [SuperDuperAnalytics](https://github.com/fortunto2/superduperai-analytics-swift) SPM package. Android, Python, servers: no client yet, POST events to its ingest endpoint (see its README). Read it with `seo traffic`, `seo retention`, `seo conversion` (`/solo:seo-cli`).
- Cloudflare Analytics for edge traffic (it sees crawlers and agents the counter never does).
- **Errors:** the platform's own reports, no third-party telemetry SDK. App Store Connect crashes + MetricKit (iOS), Play Console Android vitals (Android), Workers Logs / `wrangler tail` (Cloudflare), runtime logs on Vercel and in Docker.
- Legacy sites may still have Google Analytics; `seo ga` reads it. Don't add it to new ones.

---

## SGR — Schema-Guided Reasoning (Schemas First)

All projects built **from schemas to logic**, not the other way around. Schemas are the contract between AI agent, business logic, and UI.

### Principle: Schemas -> Logic -> UI

1. **Define the domain** — typed schemas first (models, enums, value objects)
2. **Then logic** — services work with schemas, not raw data
3. **UI last** — displays schemas, doesn't parse strings

### SGR by Stack

| Stack | Schemas | Example |
|-------|---------|---------|
| **Python** | `Pydantic BaseModel` | `class Receipt(BaseModel): amount: Decimal, category: Category` |
| **Web (TS)** | `Zod schema -> infer type` | `const ReceiptSchema = z.object({...}); type Receipt = z.infer<typeof ReceiptSchema>` |
| **iOS Swift** | `@Model` (SwiftData) / `Codable struct` | `@Model class Receipt { var amount: Decimal, ... }` |
| **Kotlin** | `data class` + `kotlinx.serialization` | `@Serializable data class Receipt(val amount: BigDecimal, ...)` |

### For AI Agents

When an AI agent works on a project, it MUST:
- **Read schemas first** — `Models/`, `schemas/`, `types/` before any work
- **Generate structured output** — through typed schemas, not strings
- **Validate at boundaries** — agent input/output goes through schema validation
- **Document the domain** — enums, value objects, aggregates as code, not comments

For LLM output, use the schema layer of the stack (Pydantic, zod, serde, `@Generable`). A separate prompt DSL (BAML) was evaluated in early 2026; no `.baml` file or dependency exists in any project, so it was dropped.

### Connection to DDD

SGR is the technical implementation of DDD:
- **Bounded Context** -> separate set of schemas
- **Aggregate** -> root schema with nested ones
- **Ubiquitous Language** -> field names and enums = language of business
- **Value Objects** -> enums and typed wrappers

---

## Error Handling

### Fail Fast
Check invariants early, before starting work. Don't mask errors.

### Graceful Degradation
At system boundaries (UI, API) — show user-friendly messages. Inside — let it crash with a clear stack trace.

### Validate at Boundaries
- User input — validate (Zod, Pydantic)
- Internal code — trust the types
- External APIs — validate responses

---

## Development Workflow

### Project Lifecycle

```
# 1. Ideation & Validation
/solo:research -> /solo:validate -> /solo:scaffold

# 2. Project Bootstrap
/solo:scaffold <name> <stack>       # Create project: structure, deps, git, GitHub
/solo:setup                         # Dev workflow config (0 questions)

# 3. Development (per feature)
/solo:plan "Feature X"              # Explore code -> spec + plan (0 questions)
/solo:build                         # plan execution, tests at seams

# 4. Distribution
/solo:seo-audit <url>               # SEO health check, score 0-100
/solo:content-gen <project>         # Content pack (video, LinkedIn, Reddit, Twitter)
/solo:landing-gen <project>         # Landing page content + A/B headlines
/solo:community-outreach <project>  # Reddit/HN/PH thread drafts
/solo:video-promo <project>         # Video script + storyboard
/solo:metrics-track <project>       # Event funnel + KPI thresholds
```

### Plan → Build — File-Based Development Workflow

Lightweight feature lifecycle through `docs/plan/` and `docs/workflow.md`. No framework, just files.

**Setup** (created via `/solo:setup`, 0 questions):
- `docs/workflow.md` — TDD policy, commit strategy, verification checkpoints

**Track = unit of work** (feature, bug, refactoring):
```
docs/plan/{name}_{date}/
  spec.md           # Specification (problem, solution, acceptance criteria)
  plan.md           # Phases, tasks, dependencies, [x]/[ ] progress
```

**Daily cycle:**
```
/solo:plan "Add user auth"    # Explore code -> spec + plan (0 questions)
/solo:build                   # task -> design -> code + tests at seams -> verify -> commit
/solo:build                   # Continue — auto-resume current track
```

### Implementation Principles

- Tests: design first -> code + tests at agreed seams -> verify; test-first when a human owns the test
- Each task = separate git commit
- Phase checkpoints: tests + linter between phases
- Auto-update `plan.md` progress markers
- On error — don't skip, fix it

### When to Use What

| Situation | Tool |
|-----------|------|
| Simple task (< 30 min) | Just do it, no plan needed |
| Feature (1-3 days) | `/solo:plan` -> `/solo:build` |
| Large feature (3+ days) | Plan, then parallel agents (see Parallel Agents) |
| Complex bug | `/solo:diagnose` |
| Refactoring | `/solo:plan` (for tracking) |

---

## Code Quality Tools

Unified linting, formatting, and type-checking toolset. All projects use pre-commit hooks.

### By Language

| Language | Linter | Formatter | Type checker | Tests |
|----------|--------|-----------|--------------|-------|
| **Python** | `ruff` (replaces flake8, isort, pyflakes) | `ruff format` (replaces black) | `ty` (Astral, extremely fast, replaces mypy/pyright) | `pytest` + `hypothesis` |
| **TypeScript** | `eslint` (flat config v9, typescript-eslint) | `prettier` | `tsc --noEmit` (strict mode) | `vitest` |
| **Bash** | `shellcheck` | — | — | `bats` (Bash Automated Testing System) |
| **Swift** | `swiftlint` | `swift-format` | Swift compiler | `XCTest` |
| **Kotlin** | `ktlint` | `ktlint --format` | Kotlin compiler | `JUnit 5` |

### Principles

- **Astral toolchain for Python** — ruff + ty + uv. One vendor, maximum speed
- **pre-commit is mandatory.** Linter + formatter + tests before commit, not after
- **Autofix by default.** `ruff --fix`, `prettier --write` — don't waste time on manual fixes
- **Type checking mandatory for Python.** `ty` (Astral) — instantaneous, replaces mypy/pyright
- **shellcheck for bash.** Pipeline scripts are critical — `set -euo pipefail` + shellcheck catch bugs before production

---

## Agent Self-Discipline

Principles for fighting AI agent degradation. Applied to all skills and pipelines.
Sources: [Ouroboros](https://github.com/razzant/ouroboros), [OpenAI Harness Engineering](https://openai.com/index/harness-engineering/), [Mitchell Hashimoto](https://mitchellh.com/writing/my-ai-adoption-journey).

### Drift Detector — recognize degradation

| Anti-pattern | What happens | Fix |
|-------------|--------------|-----|
| **Task queue mode** | Every response = "Scheduled task X" instead of working | Do the task now, don't schedule |
| **Report mode** | Writes bullet-point reports instead of acting | Code > report. Iteration without commit = not an iteration |
| **Permission mode** | Asks "should I?" when it already knows the answer | Act, escalate only on genuine ambiguity |
| **Amnesia** | Forgets context after 3 messages | Re-read CLAUDE.md and task context |
| **Scope creep** | Fixes one thing, refactors half the project | One commit = one task. No more |

### Complexity Thresholds

- **Function > 150 lines** -> decompose. No exceptions
- **Module > 1000 lines** -> split. One module ~ one LLM context
- **CLAUDE.md > 40,000 chars** -> trim. Map, not encyclopedia
- **Plan > 15 tasks** -> split into multiple tracks
- Minimalism is about code, not capabilities. Do more with less code.

### Evolution = Commit

- Iteration without commit = not an iteration
- Analysis without action = preparation, not progress
- Each commit = one coherent transformation

### Harness First

When agent makes a mistake — don't retry the prompt, fix the harness:
1. Simple issues -> update CLAUDE.md (constraints, Do/Don't)
2. Recurring issues -> linter or structural test
3. Pattern works well -> capture as golden principle

> "When the agent struggles, treat it as a signal — fix the harness, not the prompt."

---

## Memory Hierarchy Maintenance

Claude Code loads CLAUDE.md files, rules, and auto-memory at session start. Keeping this hierarchy clean reduces context waste and improves agent accuracy.

### Loading Order

1. User memory (`~/.claude/CLAUDE.md`) — personal preferences, stack bias
2. User rules (`~/.claude/rules/*.md`) — universal conventions (AI comments, Context7)
3. Auto-memory (`~/.claude/projects/{key}/memory/MEMORY.md`) — cross-session learning, first 200 lines
4. Project hierarchy (root to CWD) — each level: `CLAUDE.md`, `.claude/rules/*.md`

### Principles

- **Inheritance over duplication.** Generic info lives at parent level, project-specific at leaf. Don't repeat AWS docs in every project — put them in the workspace CLAUDE.md
- **Conditional rules for domain content.** Large domain-specific sections (analytics, deployment, MCP) belong in `.claude/rules/{topic}.md` with `paths:` frontmatter. They load only when working on matching files
- **40k char budget.** Total startup context should stay under 40k chars. Use `/memory-audit` to check
- **CLAUDE.md is a map, not an encyclopedia.** Quick reference: structure, commands, key files, constraints. Move detailed docs to rules or separate files
- **Self-contained fallback.** Each project should work if cloned standalone — add brief Prerequisites section pointing to parent for full docs
- **User-level rules for universal patterns.** Conventions used across all projects (AI comments, library docs lookup) belong in `~/.claude/rules/`, not duplicated per project

### Maintenance Checklist

| When | Action |
|------|--------|
| New project | Run `/memory-audit` to check inheritance chain |
| CLAUDE.md > 300 lines | Extract sections to conditional `.claude/rules/` |
| Same section in 2+ files | Move to highest common parent |
| Rule > 30 lines without `paths:` | Add `paths:` frontmatter or move to CLAUDE.md |
| New workspace | Set up parent CLAUDE.md with shared infra docs |

### Audit Tool

```bash
# Rich tree display + optimization hints
uv run python solo-factory/scripts/memory_map.py /path/to/project --audit

# All projects in directory
uv run python solo-factory/scripts/memory_map.py --all-projects --audit

# Or via skill
/memory-audit [path]
```

---

## Skills Development (Claude Code / Agent Skills)

Skills are reusable instruction packages (folder with `SKILL.md`) that teach Claude specific workflows. Based on [Anthropic's Complete Guide to Building Skills](https://docs.anthropic.com).

The mechanics below cover structure and frontmatter. For *why* a skill behaves predictably — invocation trade-offs (context load vs cognitive load), the information hierarchy, leading words, and the six failure modes (no-op, duplication, sediment, sprawl, negation, premature completion) — read `skills/skill-audit/references/writing-skills.md`, and score a skill with `/solo:skill-audit`.

### Structure

```
your-skill-name/
├── SKILL.md            # Required — instructions + YAML frontmatter
├── scripts/            # Optional — executable code (Python, Bash)
├── references/         # Optional — docs loaded as needed
└── assets/             # Optional — templates, fonts, icons
```

### Progressive Disclosure (3 levels)

1. **Frontmatter** (always in system prompt) — name + description, enough for Claude to decide when to load
2. **SKILL.md body** (loaded when relevant) — full instructions and guidance
3. **Linked files** (on-demand) — references/, scripts/ — Claude navigates as needed

This minimizes token usage while maintaining specialized expertise.

### Frontmatter Rules

```yaml
---
name: kebab-case-name
description: What it does + when to use it + key capabilities. Under 1024 chars.
---
```

- **name:** kebab-case only, no spaces/capitals/underscores, should match folder name
- **description:** include trigger phrases users would say. Formula: `[What it does] + [When to use it] + [Key capabilities]`
- **File must be exactly `SKILL.md`** (case-sensitive, no variations)
- No XML angle brackets (`< >`) in frontmatter
- No `README.md` inside skill folder — all docs go in SKILL.md or references/

### Writing Instructions

- Be specific and actionable (command examples with expected output, not "validate the data")
- Include error handling (common issues, troubleshooting steps)
- Reference bundled resources clearly (`consult references/api-guide.md for...`)
- Keep SKILL.md under 5,000 words — move detailed docs to `references/`
- Use bullet points and numbered lists over prose
- Put critical instructions at the top

### Description Quality (triggers)

Good descriptions include trigger phrases users would actually say:

```yaml
# Good — specific + triggers
description: Manages sprint workflows including task creation and tracking.
  Use when user mentions "sprint", "Linear tasks", or "create tickets".

# Bad — too vague
description: Helps with projects.

# Bad — too technical, no user triggers
description: Implements the Project entity model with hierarchical relationships.
```

### MCP Conditional Pattern

Skills should work with AND without MCP tools. Use "IF available" pattern:

```markdown
IF MCP tool `create_project` is available, use it.
Otherwise, generate the project structure locally.
```

### Project-Level Skills

Skills in `.claude/skills/` are scoped to that project. Place domain-specific workflows here rather than at user-level (which loads everywhere).

| Scope | Location | When |
|-------|----------|------|
| User-level | `~/.claude/skills/` | Universal workflows (rare) |
| Plugin | `solo-factory/skills/` | Shared across all projects via plugin |
| Project | `project/.claude/skills/` | Domain-specific (CRM, deployment, etc.) |

### Context Budget

Skills are on-demand (not counted in base memory budget), but too many enabled skills degrade performance. Keep SKILL.md under 5,000 words. If you have 20+ skills enabled, consider selective enablement or skill "packs" for related capabilities.

### Testing

1. **Trigger test:** does it activate on relevant queries and NOT on unrelated ones?
2. **Functional test:** does it produce correct output?
3. **Performance comparison:** fewer messages, fewer errors, less tokens than without skill?

Iterate on one task until it succeeds, then extract into a skill.

---

## Agent-Readable Content (Markdown for Agents)

All content sites (blogs, landing pages, docs) should serve markdown versions for AI agents. Reduces token usage ~80% and makes content accessible to Claude Code, Cursor, and other agents.

### Cloudflare Markdown for Agents

If the site is behind Cloudflare (Pro/Business/Enterprise) — enable "Markdown for Agents" in dashboard (Quick Actions). Any request with `Accept: text/markdown` returns clean markdown instead of HTML.

```bash
curl https://example.com/blog/post -H "Accept: text/markdown"
# Response: Content-Type: text/markdown, x-markdown-tokens: 725
```

### /llms.txt — Discovery File for Agents

Every content site should have `/llms.txt` at root — a content map for AI agents (like robots.txt for LLMs).

```markdown
# MySite
> Brief description of the site

## Docs
- [Getting Started](/docs/start): Setup guide
- [API Reference](/docs/api): Full API docs
```

### Implementation by Stack

| Stack | How to implement |
|-------|-----------------|
| **Astro (Cloudflare Pages)** | Enable CF Markdown for Agents + static `public/llms.txt` + content collections expose `.md` raw |
| **Next.js (Vercel/CF)** | Route handler `app/llms.txt/route.ts` + MDX/content as API (`Accept: text/markdown` -> raw markdown) |
| **Cloudflare Workers** | Enable CF Markdown for Agents in dashboard. Custom: check `Accept` header, return markdown |
| **Any behind Cloudflare** | Dashboard -> Quick Actions -> Markdown for Agents (toggle) |

### Principles

- **Markdown is first-class.** Content stored as markdown, HTML generated from it, not the other way around
- **Content negotiation.** `Accept: text/markdown` -> markdown, else HTML. `x-markdown-tokens` header in response
- **llms.txt mandatory** for content sites. Auto-generated from sitemap or content collections
- **Content-Signal header.** `Content-Signal: ai-train=no, search=yes, ai-input=yes` — control how AI uses your content

Ref: https://blog.cloudflare.com/markdown-for-agents/
Ref: https://llmstxt.org/

---

## Parallel Agents

Evidence: one operator, ~20 concurrent sessions on one machine, Oct-Dec 2026.

- **One writer per repository, one worktree per parallel session.** Two agents pushing to one
  ref race (`cannot lock ref ... expected <sha>`); on a push race, fetch and retry, never force.
  Hooks that write state must not assume `.git` is a directory: in a worktree it is a file
  (`NotADirectoryError`); resolve it with `git rev-parse --git-dir`.
- **Each agent owns its files**; tasks carry explicit dependencies; coordination is by message.
- **Resume, don't relaunch.** An agent stopped by a transient API or network error still holds
  its context and half-done edits; a fresh one re-reads everything and may redo or undo work.
- **A shared simulator, port or database is a shared lock.** A neighbour session's test suite
  killed a Swift simulator run; give each run its own simulator and delete it after.
- **Verify what another agent or model reports before it becomes a task.** A read-only role
  audit on a second model (5 minutes, no Claude quota) returned 8 findings: 2 proven new, 2
  already known, 4 dropped on checking. Replaying two closed fixes on that model from their
  parent commits: both passed the held-out tests, one still left the reported symptom in place.
  Score a comparison by the held-out test AND a read of the diff against the symptom.
- **A background agent or CLI that waits on stdin hangs forever.** Start it with `</dev/null`.

---

## Lessons From Measured History

Each rule follows a decision and its outcome (reasoning and incidents: `docs/harness-case-log.md`).
Numbers come from the author's own projects, not from benchmarks.

### Receipts are not state

- **Read the state the action should have changed.** `simctl launch FOO=1` passes `FOO=1` as an
  argument, not an env var (`SIMCTL_CHILD_FOO=1` works); `simctl privacy grant` exits 0 without
  granting; a commit wrapper printed "3 files changed" without creating a commit; a push with
  truncated pre-push output had not reached the remote. After the action: `git log -1`,
  `git status -sb`, a probe of the live endpoint. A commit hash is a receipt for a repository,
  not for a running service: a fix announced in the present tense was not deployed and the old
  code kept serving.
- **A program prints the value it read at startup** (a flag, a config, a threshold). No line means
  it is not reading, not that the flag is off.
- **An automated proof of a deliverable needs one known-bad sample.** A film checker passed
  reverse-video with the "reverse sound" box empty and a converter demo showing 212 MB vs 1.6 MB;
  only frame-by-frame review caught them.

### Tests and checks must be able to fail

- **Assert the verdict, not the message.** A test checked for the sentence "could NOT be
  measured" while the tool printed REPAIR two lines below it.
- **Delete the guard and watch a test die.** Replacing a circuit breaker's `break` with `:`
  killed 0 tests: the counter was tested, the action was not. After the fix, ignoring the verdict
  kills 1 test and an unreachable limit kills 3. Mutation score is the regression metric.
- **A rule written down is not a mechanism.** Three outcomes of a read-back were labels, not
  branches: all exited 0. A rule that asks the agent not to take the easier path loses to the
  easier path; make the check fail instead.
- **In-place patch tools work on a copy**, or restore from outside the process: `try/finally`
  survives exceptions and Ctrl-C but not SIGTERM or SIGKILL, and a command timeout is SIGTERM. A
  mutation run killed that way left `if True:  # mutant` on disk, and the next check matched the
  comment, not the guard.
- **Run a bulk rewriter twice on a copy before the real run.** 46 files rewritten in place: the
  second run changed 0, the first changed 2 that nobody had noticed were missing a block.
- **A list that is mostly noise gets skimmed, and the real item with it.** 1 of 5 waiting threads
  needed an answer. Give the list a "seen" mark that a newer event resets.

### Measure before you trust a number

- **Every measurement gets a null test or a known-answer check before it drives a decision.** A
  sky-photo meter read 2 of 102 dataset shots; a null test on mirrored photos reached the old
  8-match threshold on 2.7% of guesses, 15 matches on 0.08%, never 18, while real solves had
  37-71. Threshold moved 8 to 15. A search run whose known-answer check showed 46% error had used
  the wrong evaluator version.
- **Reconcile a metric against a second source.** A search metric summed only the listed top
  queries: ~60 clicks a week against 919 in the per-page table, and three bets were judged on the
  60. npm showed 683 downloads, 510 of them on the day three versions were published (mirrors and
  scanners). Check the daily curve before citing a count.
- **Cross-check a model estimate against an observation.** An air-quality model said PM2.5 130
  for a city where ten sensors agreed on 6.7 (about 19x). Observations are primary; the model is a
  fallback whose weight falls as they diverge.
- **Measure before pruning.** Shelving 24 never-called skills moved the context preamble by 43 of
  67,900 tokens: noise. One meter run read 57.5k and another 68k; use the median of three.

### Search and ML work

- **Order of controls: uniform, then the exact cheap signal, then the learned model.** On a
  combinatorial search the exact one-step gain alone found 278 of 288 tight results against the
  learned proposal's 71 of 160 on the same box; extended to a full-neighbourhood heat bath it found
  745 in 30 s on one thread where a plain anneal found 1 in 300 s. Adding the net's prior on top
  lowered the hit rate. If the score counts small certificates, one enumeration gives the exact
  change for every single move.
- **Check thread defaults on shared boxes.** A library thread-count default made a search with no
  model in it look 100x slower for half an hour.
- **The hot loop goes to Rust.** The same swap search ran 11x faster per thread than Python.

### Agents and tools

- **Fewer tools, batch tools, trust labels.** A CRM agent went from 16 tools to 10 in the prompt
  plus 5 loaded on demand; one batch-read tool took the hardest task from 48 tool calls to 4
  (batch pays at 3+ saved round-trips); every read output carried `[path | trusted/untrusted]`; a
  deterministic pre-classifier blocked obvious attacks before any model call at zero token cost;
  repairing broken JSON before a write turned ~15% of failed writes into successes.
- **The architecture does most of the work, the model the margin.** Free open-weight models matched
  the most expensive one on the 43-task dev set (41/43) and scored 67/104 on the production set; a
  ~$5 run on a small hosted model scored 81/104.
- **Unattended paths never block on a prompt.** An interactive question in a deploy skill stalled
  an unattended pipeline for 7 iterations across 3 projects before it was suppressed.
- **A hook's output must be seen reaching the model.** A Stop hook that returned
  `additionalContext` with `continue: true` never reached it; only a top-level `decision: block`
  with `reason` did.

### Always-loaded text has a budget

- **A rules file states rules; how they were found goes in a doc nobody loads.** User rules were
  37.7 KB (~9.4K tokens) in every session, one file 76% narrative. After the split: 472 lines to
  100, total 37.7 to 16 KB. A pointer to a 41 KB reference was opened in 0 of ~3,500 sessions; a
  rule that loads itself is read when it matters.
- **A rule with no check is an aphorism.** Four principle files no session had read, and a
  decision prompt nobody used, became one card of eight rules with the check beside each.
- **Fix the cause, not the symptom.** A retry, a warning or a suppression added to an automation
  is a debt; fix the resource, and name any workaround kept on purpose.

### Rented compute

- **Destroy, don't stop, a rented box you no longer want.** A queued `start` fired two days later
  and idled ~36 h at $0.32/h (~$12.4, paid by auto top-up).
- **Ship inputs once per box, not per worker slot.** One 5 MB file times 62 slots over a home
  uplink saturated the coordinator, heartbeats stopped, and the watchdog destroyed the box.
- **Splitting one stateful run into chunks does not parallelize**; only independent runs do.
- **An ssh hang may be the local agent.** `-o IdentityAgent=none` isolated a hang that had been
  blamed on the box; the box was rebooted by mistake and ~11 queued jobs died.

### Privacy, identity, numeric code

- **The store privacy declaration must match what the server keeps.** An audit found a proxy
  retaining typed user questions for 30 days while the manifest declared only product interaction.
- **A hash of IP and User-Agent is not an identity.** Two agents behind one egress IP could read
  each other's notes.
- **Recursive DSP and filters: sanitise NaN/Inf at the input** (one bad sample poisons state
  forever); no heap allocation in a realtime callback; a DC blocker before any feedback loop;
  never `f32::clamp(lo, hi)` with data-dependent bounds (it panics in release when `lo > hi`); a
  bypassed instrument still drains its note events.

---

## Background Jobs and Pipelines

Tool selection: **cron -> CF Workers Cron -> Prefect -> Temporal -> Trigger.dev**

**Rule:** start with cron. Move to Temporal when you need fan-out, retry, and multiple projects on one VPS.

---

*These principles are injected into every PRD during generation.*
