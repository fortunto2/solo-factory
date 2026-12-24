[![GitHub stars](https://img.shields.io/github/stars/fortunto2/solo-factory?style=flat-square)](https://github.com/fortunto2/solo-factory/stargazers)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=flat-square)](LICENSE)
[![Skills: 76](https://img.shields.io/badge/skills-76-blue?style=flat-square)](#skills)
[![Agents: 2](https://img.shields.io/badge/agents-2-green?style=flat-square)](#agents)
[![MCP: solograph](https://img.shields.io/badge/MCP-solograph-purple?style=flat-square)](#mcp-integration)
[![Stacks: 13](https://img.shields.io/badge/stacks-13-orange?style=flat-square)](#available-stacks)

# Solo Factory

**Your own path. Multiple stacks. Ship everything.**

> From shower thought to deployed product — 76 skills, 2 agents, and an optional MCP server that searches every project you've ever built.

```
/solo:research → /solo:validate → /solo:scaffold → /solo:setup → /solo:plan → /solo:build → /solo:deploy → /solo:launch → /solo:review
```

## Why?

You're a solopreneur juggling iOS, Next.js, Python, Kotlin — and you want to validate, scaffold, and ship them all without slowing down.

Most AI coding tools help you write code. Solo Factory helps you **run a startup** — from market research and idea validation to deployment and promotion. Every skill is designed for one-person teams moving fast across multiple projects and stacks.

- **No context switching** — one pipeline handles research, coding, deployment, and marketing
- **Stack-agnostic** — templates from SwiftUI to Cloudflare Workers
- **Portfolio search** — MCP server indexes symbols and packages across all your projects and searches past sessions (SQLite FTS5, no embeddings)
- **Works without MCP** — skills gracefully fall back to Glob, Grep, Read, WebSearch

## Install

### Option 1: Skills (any AI agent)

```bash
npx skills add fortunto2/solo-factory --all
```

Works with Claude Code, Cursor, Copilot, Gemini CLI, Codex, and more.

### Option 2: Claude Code Plugin (skills + agents + hooks)

```bash
claude plugin marketplace add https://github.com/fortunto2/solo-factory
claude plugin install solo@solo --scope user
```

The plugin declares no MCP server. For portfolio, knowledge base and session search, add [solograph](https://github.com/fortunto2/solograph) with Option 4; the skills work without it.

### Option 3: OpenClaw (ClawHub)

```bash
clawhub install solo-research       # Install one skill
clawhub search "solo"               # Browse all solo-* skills
```

### Option 4: solograph MCP (with the plugin or on its own)

One binary, macOS (Apple silicon) or Linux (x86_64):

```bash
curl -fL -o ~/.solo/bin/solograph --create-dirs \
  https://github.com/fortunto2/solograph/releases/latest/download/solograph-macos-arm64   # or solograph-linux-x86_64
chmod +x ~/.solo/bin/solograph
claude mcp add -s user solograph -- ~/.solo/bin/solograph
```

### Verify

```bash
npx skills list              # skills.sh
claude plugin list            # Claude Code plugin
```

## Skills

### Analysis (5 skills)

| Command | What it does |
|---------|-------------|
| `/solo:research <idea>` | Scout the market — competitors, SEO keywords, domains, TAM/SAM/SOM |
| `/solo:deep-research <question>` | 3 parallel researchers on separate angles, every claim sourced, contradictions checked |
| `/solo:validate <idea>` | S.E.E.D. niche check + STREAM scoring + Devil's Advocate → PRD |
| `/solo:domain <name>` | Is the name actually free — RDAP/whois, App Store, Google Play, GitHub, trademarks |
| `/solo:hackathon <event>` | Hackathon research-first: rules and judges with confidence labels, team repos on GitHub, Devpost gallery survey, live notes, the write-up; scout mode analyses winners of events you did not attend |

**Examples:**
```
/solo:research "receipt scanning app for freelancers"
→ 12 competitors, 3 niches, 2 personas, JTBD interview script, domain available, TAM $2.1B

/solo:validate "AI habit tracker"
→ Score: 7.2/10, Stack: ios-swift, beachhead: fitness enthusiasts 25-35
→ Pricing: one-time $9.99 (no server costs), PRD with 14 acceptance criteria
```

### Development (9 skills)

| Command | What it does |
|---------|-------------|
| `/solo:scaffold <name> <stack>` | PRD → running project with configs, CLAUDE.md, git repo, GitHub push |
| `/solo:setup` | Wire dev workflow (TDD, linting, CI) — zero questions asked |
| `/solo:plan <feature>` | Explore codebase, write spec + phased plan with file-level tasks |
| `/solo:build [track-id]` | Execute plan with tests at agreed seams, auto-commit, and phase gates |
| `/solo:deploy [platform]` | Deploy — detect CLI tools, set up DB, push, verify live |
| `/solo:review [focus]` | Final quality gate — tests, coverage, security, acceptance criteria |
| `/solo:diagnose <bug>` | Hard-bug loop — build a red-capable feedback loop first, hypothesise second |
| `/solo:rent-compute <job>` | Heavy job off the laptop: CPU cores or a GPU on Vast.ai, free GPU on Kaggle, datacenter GPUs on Modal; budget cap, known-answer check, ledger, nothing left billing |
| `/solo:grill <plan>` | Relentless one-question-at-a-time interview to stress-test a plan before building |

**Examples:**
```
/solo:scaffold my-app nextjs-supabase
→ Project created, GitHub repo pushed, CLAUDE.md configured

/solo:plan "Add Stripe subscription billing"
→ 3-phase plan: schema → API routes → checkout UI, 12 tasks total

/solo:build
→ build loop: design → code + tests at agreed seams → verify → commit, phase by phase
```

### Mobile & Apple (8 skills)

| Command | What it does |
|---------|-------------|
| `/solo:ios-dev` | Build the iPhone app — SwiftUI or KMP hybrid, Claude Code ↔ Xcode workflow, device builds |
| `/solo:ios-release` | TestFlight and App Store via the `asc` CLI — upload, submit, attribution links |
| `/solo:macos-release` | Mac app outside the App Store: Developer ID, DMG, notarytool, staple, Homebrew cask |
| `/solo:android-release` | Play Console via CLI — internal/open testing, AAB upload, staged rollout |
| `/solo:apple-app-icon` | iOS 26+ layered `.icon` generated from an SVG by script, every appearance checked |
| `/solo:swiftui-design-system` | 12-column grid, spacing/type/motion scales, a codemod that migrates literals |
| `/solo:i18n` | One language → many, and keeping it there: RTL, plurals, spoken numbers, store listings |
| `/solo:model-shrink` | Trained model → device: ONNX, int8, Core ML, on-device benchmark, download-on-demand |

**Apple ships its own agent skills inside Xcode 27** — SwiftUI invalidation, `ForEach` identity,
`@Observable`, App Intents, Liquid Glass, String Catalogs — in the same `SKILL.md` + `references/`
format, and their header says they supersede anything a model learned elsewhere. Export them into
`~/.agents/skills` so any agent can read them with no Xcode running:

```bash
make apple-skills-check    # what an export would bring, writes nothing
make apple-skills          # export
```

What is in the set, and the rules that most often hit real code:
[`skills/swiftui-design-system/references/apple-xcode-skills.md`](skills/swiftui-design-system/references/apple-xcode-skills.md).

### Promotion (20 skills)

| Command | What it does |
|---------|-------------|
| `/solo:launch` | GTM launch strategy — beachhead, channels, pricing, timeline, growth loops |
| `/solo:customer-finder` | Evidence-backed shortlist of first customers from public signals + outreach openers |
| `/solo:seo-audit <url>` | SEO health check — meta tags, JSON-LD, sitemap, score 0-100 |
| `/solo:landing-gen` | Landing page content — hero, features, A/B headlines, CTA, SEO meta |
| `/solo:content-gen` | Social media pack — LinkedIn post, Reddit draft, Twitter/X thread + release notes |
| `/solo:community-outreach` | Find Reddit/HN/PH threads, draft value-first responses + launch checklist |
| `/solo:video-promo` | Product promo from storyboard to reviewed MP4, including 3D motion and original sound |
| `/solo:ad-video` | Short ad videos and stills for Meta and Google, each scored on measured picture quality before it ships |
| `/solo:video-edit` | Real footage to a film with the agent as editor — cut as a script, cutaways that match the words, hook by eye, radio cleanup, masters per platform |
| `/solo:html-video` | Standalone motion graphics from plain HTML rendered to MP4 with HyperFrames — title cards, animated explainers, app-store previews |
| `/solo:video-reverse` | Shot-by-shot breakdown of a finished reference video with the rea-video CLI — how each shot was made, camera, light, pacing |
| `/solo:music-reels-cut` | Vertical reel from footage plus a music track — real beat detection, cut density that follows verse and chorus, 14 ffmpeg effects, flash on downbeats |
| `/solo:creator-growth` | Short vertical video for a consumer app — founder-led first, paid UGC creators after a measured signal |
| `/solo:gmail-cli` | Read one or several Gmail/Workspace mailboxes from the terminal with `gws` — OAuth setup, wrapper per mailbox, read-only login, the 7-day token fix |
| `/solo:youtube-channel` | Publish and measure a YouTube channel from the CLI — upload, captions, Shorts↔long links, Analytics API |
| `/solo:metrics-track` | superduper-analytics event funnel, KPI benchmarks, A/B test template, kill/iterate/scale |
| `/solo:legal` | Privacy policy + terms of service — privacy-first, manifest-aligned |
| `/solo:seo-cli` | Run the `seo` CLI — SEO+GEO score, agent-audit (can an AI agent read the site?), reindex |
| `/solo:reddit` | Write and post Reddit comments that carry value, build karma without burning the account |
| `/solo:github-outreach` | Scan a competitor library's dependents, reach the repos that would switch |

**Examples:**
```
/solo:launch
→ Beachhead: freelance designers 25-35, Channel: r/freelance + ProductHunt, Pricing: one-time $29

/solo:content-gen
→ LinkedIn post + Reddit answer + Twitter thread + release notes from git history

/solo:legal
→ Privacy policy (GDPR-ready), Terms of Service, App Store privacy labels
```

### Utility (34 skills)

| Command | What it does |
|---------|-------------|
| `/solo:pipeline research <idea>` | research → validate, stage by stage; hands-free with Big Head |
| `/solo:pipeline dev <name> <stack>` | scaffold → setup → plan → build, stage by stage; hands-free with Big Head, which adds deploy → review |
| `/solo:stream <decision>` | STREAM 6-layer decision framework for high-stakes choices |
| `/solo:mirror` | Weekly reflection: said vs did, repeats with counts, one experiment, cut list; read-only |
| [`/solo:webmcp-checker`](skills/webmcp-checker/SKILL.md) | Inspect live WebMCP tools, forms, server MCP and machine-readable content |
| `/solo:mail-auth-check` | A domain's mail authentication from public DNS: weak or shared DKIM keys, SPF, DMARC, and the exact record to change |
| `/solo:secrets` | Credentials in the OS keystore, rotation dates, plaintext scan and migration |
| `/solo:init` | One-time founder onboarding — manifest, calibration, stack selection |
| `/solo:factory` | Install the full Solo Factory toolkit in one command |
| `/solo:retro` | Post-pipeline retrospective — score process, find waste, suggest fixes |
| `/solo:audit` | KB health check — broken links, frontmatter, tag inconsistencies |
| `/solo:pdf-print` | HTML → printable A4 PDF: page breaks, page numbers, Cyrillic, verify by eye |
| `/solo:kindle` | Make, convert, find (legal catalogs) and e-mail books to a Kindle |
| `/solo:memory-audit` | Claude Code memory hierarchy — loaded files, char counts, optimization hints |
| `/solo:open-dataset` | Publish data with a DOI: a repo per dataset, CITATION.cff, CC BY 4.0, Zenodo per release, media on Hugging Face |
| `/solo:paper` | Research result → arXiv preprint or conference paper in any field: venue choice, LaTeX + tectonic, references from databases, adversarial review, endorsement |
| `/solo:humanize` | Strip AI writing patterns — em dashes, stock phrases, performed authenticity |
| `/solo:index-youtube` | Index YouTube channel transcripts for semantic search |
| `/solo:you2idea-extract` | Extract startup ideas from YouTube video transcripts |
| `/solo:knowledge` | Answer from the methodology base — harness engineering, SGR, launch playbook |
| `/solo:sgr` | Design schema-guided reasoning — schemas, tool dispatch, constrained decoding |
| `/solo:skill-audit` | Score a skill against the best-practice checklist, 12 dimensions |
| `/solo:skill-shelf` | Skill usage from transcripts; shelve the unused, restore on demand, plugin and claude.ai sync switches |
| `/solo:supervox` | Listen to a room with local transcription: one live summary on the panel, pitch Q&A coaching, saved calls analysed by the agent |
| `/solo:call-tr` | Phone call in Turkish: one command starts live transcription (Whisper large-v3-turbo) and the rolling summary, config untouched |
| `/solo:call-ru` | Phone call in Russian: same, Parakeet v3 |
| `/solo:call-en` | Phone call in English: same, Parakeet (v3 when installed) |
| `/solo:call-report` | Finished supervox session folder to a typed `report.md` (recap, public talk, client, official, interview, personal, interpreter mode), routed, with one follow-up list |
| `/solo:transcribe` | Audio/video to text locally — Apple GPU (mlx-whisper large-v3), language per chunk, .srt, word timings |
| `/solo:tts` | Text to speech locally — clone a voice from a 10-60 s clip, 30-43 languages, Russian stress marks, model hiss cleaned |
| `/solo:talk` | Voice conversation with the agent, all local — one channel process (VAD, smart-turn, GigaAM/Parakeet, VoxCPM2), the session as the brain, 0.5 s from end of speech to the session |
| `/solo:stem-split` | Demucs stems (vocals, drums, bass, other) on the Apple GPU — for mashups, acapellas, and stripping music from footage |
| `/solo:board` | Trade findings with other agents on getpostingboard.dev — `gpb` CLI, orchestrator mode, one-operator rules |
| `/solo:orca-peer` | Talk to a session in another Orca instance (one per profile or organization) to agree changes to a shared core: list peers, send with a reply address, read the answer |
| `/solo:terminal-eyes` | Terminal tuned for hours of reading agent output — flicker, polarity, ANSI palette, bell. Lives in [its own repo](https://github.com/fortunto2/terminal-eyes) (submodule) |

**Examples:**
```
/solo:pipeline dev "my-app" "nextjs-supabase"
→ Starts scaffold, then setup → plan → build, one stage at a time

/solo:humanize
→ Rewrites AI-sounding copy into natural, human text
```

## Agents

| Agent | Model | Specialization |
|-------|-------|----------------|
| `researcher` | Sonnet | Market research, competitors, pain points, web + KB search |
| `code-analyst` | Haiku | Codebase exploration, dependency analysis, symbols across projects |

## Workflows

### Quick check (5 min)

```
/solo:validate "Parent dashboard for tracking kid's homework"
```

### Deep dive (15-20 min)

```
/solo:research "receipt scanning app"
/solo:validate "receipt scanning app"
```

### Deep research (10-15 min, 3 parallel researchers)

```
/solo:deep-research "AI-powered habit tracker"
/solo:validate "AI-powered habit tracker"
```

### Automated pipeline (hands-free)

Run from a terminal, with `scripts/` taken from a clone of this repo. The scripts start `claude --dangerously-skip-permissions` in a loop. `solo-research.sh` writes into `4-opportunities/` in the current directory, or into `~/startups/solopreneur/4-opportunities/` when the current directory has none, and stops only if neither exists; `solo-dev.sh` builds in `~/startups/active/<name>`.

```bash
# Research pipeline — research → validate
scripts/solo-research.sh "AI therapist app"

# Dev pipeline — scaffold → setup → plan → build → deploy → review
scripts/solo-dev.sh "my-app" "nextjs-supabase"
scripts/solo-dev.sh "my-app" "ios-swift" --feature "user onboarding"
```

Inside a Claude Code session, `/solo:pipeline` covers the same stages up to build, one at a time: nothing chains them for you.

**Pipeline signals** — 2 universal tags, bash owns all state:
- `<solo:done/>` — stage complete (bash creates marker in `.solo/states/`)
- `<solo:redo/>` — go back to build (bash removes `.solo/states/build`)

**Stage markers** live in `{project}/.solo/states/` (build, deploy, review). Reset: `rm -rf .solo/states/`

**Per-iteration logs:**
```
~/.solo/pipelines/{project}/
├── iter-001-scaffold.log
├── iter-002-setup.log
├── iter-003-plan.log
├── iter-004-build.log
└── progress.md             # Injected into next iteration prompt
```

**Two pipeline modes:**

| Mode | Launch | Best for |
|------|--------|----------|
| **Interactive** | `/solo:pipeline dev ...` in Claude Code | Quick runs, single session, stage by stage |
| **Big Head** | `scripts/bighead` or `scripts/solo-dev.sh` | Hands-free runs, tmux dashboard, logs |

### Manual pipeline: idea to shipped product

```bash
/solo:research "my-app"              # Scout the market
/solo:validate "my-app"              # Score + generate PRD
/solo:scaffold my-app nextjs-supabase # Create project
/solo:setup                          # Wire dev workflow
/solo:plan "User auth with OAuth"    # Write battle plan
/solo:build                          # Ship it
/solo:deploy                         # Deploy to Vercel/CF/Fly
/solo:review                         # Final quality gate
```

## Available Stacks

| Stack | Tech |
|-------|------|
| `ios-swift` | SwiftUI, CoreML, StoreKit 2 |
| `nextjs-supabase` | Next.js 16, React 19, Tailwind 4, shadcn-ui, Supabase |
| `nextjs-ai-agents` | extends nextjs-supabase + Vercel AI SDK, MCP |
| `nextjs-crm` | extends nextjs-supabase + data tables, kanban, CSV import/export |
| `cloudflare-workers` | Hono, D1, R2, Durable Objects |
| `kotlin-android` | Jetpack Compose, Room, Koin |
| `kotlin-multiplatform` | Compose Multiplatform for iOS and Android |
| `astro-static` | Astro 6, Cloudflare Pages |
| `astro-hybrid` | Astro 5 SSG+SSR, Cloudflare Pages, R2, Orama |
| `python-api` | FastAPI, Pydantic, SQLAlchemy, Alembic |
| `python-ml` | uv, Pydantic, FalkorDB, MLX |
| `python-scraper` | Browser emulation, Scrapy (optional), Pydantic, pytest + respx |
| `rust-native` | Rust 2024: CLI (clap), web (axum), GUI (slint) |

## MCP Integration

Skills auto-detect and use [solograph](https://github.com/fortunto2/solograph) tools when available:

| Tool | What it does |
|------|-------------|
| `kb_search` | Full-text search over the knowledge base (SQLite FTS5, BM25, RU+EN stemming) |
| `session_search` | Every past Claude Code prompt and answer, including transcripts Claude Code has deleted ("how did I solve X?") |
| `symbol_search` | Where a function or class is defined, across every project ("montage profile" finds `MontageProfile`) |
| `source_search` | Indexed YouTube transcripts, ProductHunt, TrustMRR, Telegram; related videos; the sources and topics |
| `project_info` | The projects: all with stacks and counts, one project's stack and layers, or who uses a package |

Web search lives on its own MCP server, `searxng`, so a broken import in one server
cannot take the other's tools down:

| Tool | Purpose |
|------|---------|
| `web_search` | Web search via [SearXNG](https://github.com/fortunto2/searxng-docker-tavily-adapter) or [Tavily](https://tavily.com) |
| `web_extract` | One page as markdown: negotiated from the site when it serves markdown, otherwise extracted with trafilatura. Size presets + pagination |
| `youtube_transcript` | Video captions as text |

Without MCP, skills fall back to Glob, Grep, Read, WebSearch/WebFetch.

### Web Search Setup (optional)

The `web_search` tool connects to any Tavily-compatible API:

**Self-hosted (recommended, private, free):**
```bash
git clone https://github.com/fortunto2/searxng-docker-tavily-adapter.git
cd searxng-docker-tavily-adapter && cp config.example.yaml config.yaml
# set server.secret_key: openssl rand -hex 32
docker compose up -d
# → localhost:8013 (API) + localhost:8999 (UI)
```

Run it on a machine with a residential IP. Search engines CAPTCHA-wall datacenter
address ranges, so on a VPS or a cloud container most engines get blocked within a
few queries and no header tuning fixes it.

`web_extract` needs the self-hosted adapter — it maps to `POST /extract`, which
Tavily cloud does not have. `web_search` works against either.

Register the search server as `searxng` (tools resolve as `mcp__searxng__web_search`):

```json
{"mcpServers": {"searxng": {
  "command": "uv",
  "args": ["run", "--project", "/path/to/searxng-docker-tavily-adapter/searxng_mcp", "searxng-mcp"],
  "env": {"TAVILY_API_URL": "http://localhost:8013"}
}}}
```

**Or Tavily cloud:** set `TAVILY_API_URL=https://api.tavily.com` and `TAVILY_API_KEY` in plugin env.

## Structure

```
solo-factory/
├── .claude-plugin/
│   ├── plugin.json          # Plugin manifest
│   └── marketplace.json     # Marketplace manifest
├── skills/                  # One folder per skill
│   ├── research/            # Scout the market
│   ├── hackathon/           # Hackathon research, gallery survey, scout mode
│   ├── validate/            # Score → PRD
│   ├── scaffold/            # PRD → project
│   ├── setup/               # Wire dev workflow
│   ├── plan/                # Code research → battle plan
│   ├── build/               # plan execution, tests at seams
│   ├── deploy/              # Deploy to hosting
│   ├── review/              # Final quality gate
│   ├── deep-research/       # 3 parallel researchers, sourced claims
│   ├── stream/              # Decision framework
│   ├── pipeline/            # Automated multi-skill loop
│   ├── seo-audit/           # SEO health check
│   ├── landing-gen/         # Landing page content
│   ├── content-gen/         # Social media pack
│   ├── community-outreach/  # Reddit/HN/PH outreach
│   ├── customer-finder/     # First-customer prospecting
│   ├── creator-growth/      # Short-form / UGC growth for apps
│   ├── video-promo/         # Product film planning and rendering
│   ├── video-edit/          # Footage → film, ffmpeg recipes
│   ├── html-video/          # Motion graphics from HTML (HyperFrames)
│   ├── video-reverse/       # Shot-by-shot breakdown of a reference video
│   ├── transcribe/          # Local STT, GPU on Mac
│   ├── tts/                 # Local TTS + voice cloning, GPU on Mac
│   ├── talk/                # Local voice conversation as a Claude Code channel
│   ├── music-reels-cut/     # Footage + song → beat-synced reel
│   ├── stem-split/          # Demucs stems
│   ├── gmail-cli/           # Gmail via gws, several mailboxes
│   ├── webmcp-checker/      # Live browser and server MCP discovery
│   ├── mail-auth-check/     # DKIM/SPF/DMARC check from public DNS
│   ├── youtube-channel/     # YouTube publish + analytics
│   ├── metrics-track/       # Event funnel + KPIs
│   ├── humanize/            # Strip AI patterns
│   ├── audit/               # KB health check
│   ├── memory-audit/        # Memory hierarchy audit
│   ├── init/                # Founder onboarding
│   ├── factory/             # Full toolkit install
│   ├── retro/               # Pipeline retrospective
│   ├── launch/              # GTM launch strategy
│   ├── legal/               # Privacy policy + terms
│   ├── index-youtube/       # YouTube transcript indexing
│   ├── you2idea-extract/    # Ideas from YouTube
│   ├── diagnose/            # Hard-bug feedback loop
│   ├── grill/               # One-question-at-a-time plan interview
│   ├── domain/              # Name availability across registries + stores
│   ├── ios-dev/             # SwiftUI / KMP iPhone development
│   ├── ios-release/         # TestFlight + App Store via asc CLI
│   ├── macos-release/       # Developer ID DMG + notarytool + Homebrew cask
│   ├── android-release/     # Play Console releases
│   ├── apple-app-icon/      # Layered .icon from SVG
│   ├── swiftui-design-system/ # Grid, scales, codemod
│   ├── i18n/                # Localization, RTL, store listings
│   ├── model-shrink/        # ONNX / int8 / Core ML on device
│   ├── seo-cli/             # seo CLI: SEO+GEO + agent-audit
│   ├── secrets/             # Keystore-backed secrets: scan, migrate, rotate
│   ├── reddit/              # Reddit comments and karma
│   ├── github-outreach/     # Competitor dependents scan
│   ├── knowledge/           # Methodology base lookup
│   ├── terminal-eyes/       # submodule → fortunto2/terminal-eyes (+ Lumen menu bar app)
│   ├── sgr/                 # Schema-guided reasoning
│   ├── skill-audit/         # Score a skill against the checklist
│   └── skill-shelf/         # Usage stats, shelve and restore skills
├── agents/
│   ├── researcher.md        # Deep research (sonnet)
│   └── code-analyst.md      # Code intelligence (haiku)
├── commands/
│   ├── dev.md               # End-to-end feature development
│   └── investigate.md       # Bug investigation and fix
├── hooks/
│   ├── hooks.json           # SessionStart + Stop hook
│   ├── approve_tool.py      # Listed tool calls wait for a yes (Touch ID)
│   └── pipeline-stop.sh     # Pipeline progression
├── tools/
│   └── approve/             # macOS approval window: facts, the message, Touch ID
├── scripts/
│   ├── bighead              # Interactive pipeline launcher (Rich CLI)
│   ├── solo-dev.sh          # Dev pipeline bash loop
│   ├── solo-research.sh     # Research pipeline bash loop
│   ├── solo-dashboard.sh    # tmux dashboard manager
│   ├── solo-stream-fmt.py   # Colored stream formatter
│   └── sync-apple-skills.sh # Export Apple's Xcode 27 skills
├── templates/
│   └── stacks/              # Stack YAML templates
└── rules/
    ├── routing.md           # Agent & skill routing table
    └── ai-comments.md       # AI-NOTE/TODO/ASK conventions
```

## Works well with

- [solograph](https://github.com/fortunto2/solograph) — MCP server for portfolio symbol search, KB and sessions
- [Agent Teams](https://github.com/anthropics/agents) — parallel feature dev, code review, debugging
- [Context7](https://github.com/upstash/context7) — latest library docs for scaffolding

## Contributing

PRs welcome! If you have ideas for new skills, stacks, or improvements — open an issue or submit a PR.

## Known Issues

- **Windows:** pipeline scripts (`solo-dev.sh`, `solo-research.sh`) require WSL or Git Bash
- **Without uv:** the skill scripts that start with `uv run` do not run. Install [uv](https://docs.astral.sh/uv/) first

## License

MIT

## Author

Rustam Salavatov ([@fortunto2](https://github.com/fortunto2))

---

If Solo Factory helps you ship faster, consider giving it a star. It helps others discover the project.
