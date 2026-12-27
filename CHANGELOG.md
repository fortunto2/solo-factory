# Changelog

What changed for the people who install this plugin. Docs describe the current state;
history lives here. One entry per version, newest first; `scripts/check-version`
refuses a `plugin.json` version with no entry.

## 1.116.0 — 2026-12-27

- irreversible_guard: in auto mode every rule now answers with a refusal that names what to do instead (force push, deleting a remote branch, a repository or a release, project patterns), as a recursive `rm` already did. Before, it asked, and a run with nobody at the keyboard stopped there. A person runs the exact command with `! <command>`.
- secret_guard: base64 images and PDFs pass untouched. Before, a chance match inside an image was masked and the API rejected the file.

## 1.115.1 — 2026-12-26

- Stop gate: files of a tracked folder that now lives elsewhere behind a link are left out of the session's scope and counted in the note. Before, one offloaded project ended every turn of every session in that repository without a receipt.

## 1.115.0 — 2026-12-24

- `tools/approve`: a second answerer. `"remote": ["command"]` in `~/.solo/approve.json` is asked while the window waits, for example a card on a phone; the first answer wins, never for red requests, never "always". `"timeout"` there sets the default wait.
- `approve_tool.py --wait N`: `hooks.json` gives an answer up to 560 s. A session that loaded the older `hooks.json` keeps the short wait, so its hook is never killed before it can deny. Changing `~/.solo/approve.json` opens the window.

## 1.114.1 — 2026-12-24

- `irreversible_guard`: in auto mode a recursive `rm` is denied with the way out (`trash <path>`, or leave the files and report them) instead of asking, so an unattended session never waits on a prompt; force-push, remote deletes and `gh … delete` still ask. A variable the command itself sets first to a plain path (`S=/tmp/x`) is read as that path.

## 1.114.0 — 2026-12-24

- New workflow `deep-review`: reads a whole repository, a set of papers or documentation; every finding and its proposed fix is attacked by a fresh agent, one editor writes a ranked report with fix batches.
- New workflow `fix-batches`: turns that report into tested branches, one worktree per batch, with a fresh critic; it never merges.

## 1.113.0 — 2026-12-20

- `scaffold` 1.6.0 sets up the structure sensor in every new project: `scripts/entropy.py` and the shared base `templates/entropy-base.toml` (new), a data file that `extends` it, wired into `.solo-verify` and pre-commit.
- `scripts/entropy.py`: `extends` a shared base, `[repo.long]` debt for long modules, `[repo] required`, and fixes for maps at the root, `.DS_Store`, `.astro` readers, two functions of one name, folders holding only ignored content.

## 1.112.0 — 2026-12-16

- `webmcp-checker` 1.0.0 includes a local Lightpanda probe and a read-only audit of browser tools, public MCP discovery and agent-readable pages.

## 1.111.1 — 2026-12-15

- `video-promo` 2.1.0 adds camera and particle continuity, phone composition, readable match cuts and a bounded render queue for authorised local workers.

## 1.111.0 — 2026-12-15

- `video-promo` 2.0.0 supports both storyboard requests and finished films. It reuses the existing brand, render tools and score, with guidance on 3D camera motion, shared playheads and portable projects.
- `ad-video`, `video-edit`, `video-reverse`, `music-reels-cut` and `html-video` cover timed picture and audio review, including local fallback and delivery checks.

## 1.110.0 — 2026-12-12

- `deep-research` 2.1.0: the number of researchers follows how the question splits (1, 3, 4-5, 6+) instead of always three; researchers write notes per key question (takeaway, findings each with a URL, inferences, gaps) under a tool-call cap; at most one gap round; a separate report writer works from the notes alone, answer first, and drops any claim whose note has no URL; one notes folder and report per research title, follow-ups build on earlier notes.
- `paper` 1.3.0: literature search as a script over arXiv, OpenAlex and Crossref merged by DOI with a query log, a citation-graph walk and a retraction check (`citations.md`); figure correctness rules and a fresh-eyes figure review (`figures.md`); a findings ledger that only a fresh reviewer closes, open blockers stop submission (`review-checklist.md`).

## 1.109.0 — 2026-12-06

- `tools/approve`: the log says what each window was about: the facts shown (to, subject, channel, session), who asked and from which folder, how long it waited, the text as a hash and a length. `approve --log [N]` prints the last answers, with the calls a policy let through.
- `tools/approve`: every answer is also an OpenTelemetry span, written as OTLP/JSON to `~/.solo/otel/approve.jsonl` and sent to OTLP/HTTP when `OTEL_EXPORTER_OTLP_ENDPOINT` (or `"otlp_endpoint"` in `~/.solo/approve.json`) is set, e.g. a local Phoenix.
- `approve_tool.py`: a shell command's window shows the recipients and the subject it found in the command, and every window the session id.

## 1.108.0 — 2026-12-05

- `approve_tool.py`: standing exceptions are policies in `~/.claude/approve-policies.json` (or the project's `.claude/`): the list's regex, the recipients the call must stay within (`"*"` = any), an optional folder, `per_day` (default 20); red calls only with `"red": true`. A covered call runs without the window and is logged to `~/.solo/approve-policy.jsonl`.
- "Yes, always" in the window writes such a policy for that call's recipients. Offered only when the call names its recipients and is not red.
- Editing `approve-tools.txt`, `approve-policies.json` or `send-approvals.yaml` (Edit/Write, or a shell command that writes them) opens the window in red. The hook now also runs on Edit, Write, MultiEdit and NotebookEdit.
- `tools/approve`: the "always" button sits alone on the left, apart from "no" and "yes, now".
- `tools/approve`: the answer is heard: `Glass` for yes, `Bottle` for no, silence on a timeout (`sound_yes`, `sound_no` in `~/.solo/approve.json`).

## 1.107.0 — 2026-12-05

- New `tools/approve` (`make approve-install` → `~/.solo/bin/approve`): a macOS window that asks the person at the Mac before an agent's action reaches other people or deletes something. The message on white first, facts by weight (`--meta "!K=V"` headline, `#` badge, `~` minor), who asked measured by the tool, an attention level (`--level green|yellow|red`) that tints the window, a comment back to the agent, "yes, now" / "yes, always" / "no". A finger on Touch ID is the yes; keys ←/→, Return, Esc. Stays on every desktop and over full-screen apps, a menu-bar shield while waiting, a quiet sound (`~/.solo/approve.json`). JSON answer and exit code; every answer logged to `~/.solo/approve.jsonl`. See `tools/approve/README.md`.
- New hook `approve_tool.py` (PreToolUse on MCP tools and Bash): a tool call whose name matches a line in `~/.claude/approve-tools.txt` (or the project's `.claude/approve-tools.txt`), or a shell command matching a `bash:` line, opens the window and runs only on a yes. No list, no effect.
- Rule `Outbound to people` in `rules/harness-sensors.md`.

## 1.106.0 — 2026-12-05

- `mail-auth-check` 1.2.0 (and the `mail-auth` plugin): 71 selectors (resend, zoho, zmail, kl, kl2, intercom, pic, api, litesrv, mailru), SPF over 10 DNS lookups counted through includes, SPF on `send.<domain>` named, DMARC `p=none` flagged, several keys under one selector flagged, `--headers FILE` reads the real selector from a sent mail. Its SKILL.md offers solomail (`brew install fortunto2/tap/solomail`) for checking every domain a user sends from.
- New plugin `mail-auth` in this marketplace: only the `mail-auth-check` skill, for people who want the DKIM/SPF/DMARC check without the other skills. `claude plugin marketplace add fortunto2/solo-factory`, then `claude plugin install mail-auth@solo`. Outside Claude Code: `npx skills add fortunto2/solo-factory --skill solo-mail-auth-check`.
- New `ad-video`: short ad videos and stills for Meta and Google from real product material, 3D renders and generated transitions, each gated on measured picture quality.
- `supervox-chat`: `--context`/`--context-file` give the call's background (the session writes a prep card and waits for the call); inside Orca it opens its own terminal tab (`--here` keeps the current one). `call-en`, `call-ru`, `call-tr` mention it.
- `gmail-cli`: many searches over the same boxes go to a local index (solomail) instead of one API call per message.
- Sensors: a shell command that writes in another repo (`cd ../other && …`, `git -C`) gets that repo checked by the Stop gate too; a long command (over 15 s) is credited only with the files it names.
- `rent-cpu` and `kaggle-gpu` merged into one skill, `rent-compute`: a provider table (Vast.ai CPU/GPU, Kaggle, Modal) and one run discipline for all of them (written budget go, local probe, known answer first, time caps, receipts, ledger, nothing left billing). Provider details moved to `references/vast.md`, `references/kaggle.md` and a new `references/modal.md` (payment method required for GPU even on credit, `gpu="H100"` may be served by an H200 so pin `H100!`, build CUDA in the image, no `-march=native`, multiple entrypoints need `::name`). Both scripts kept under `skills/rent-compute/scripts/`.

## 1.105.0 — 2026-12-02

- New `html-video`: standalone motion graphics from plain HTML rendered to MP4 with HyperFrames.
- New `video-reverse`: shot-by-shot breakdown of a reference video with the rea-video CLI.
- `ios-dev`: driving a real iPhone with `iph` (iOS 27+) is a required step.
- Search order: built-in WebSearch/WebFetch first, SearXNG second.
- Sensors: writes made by shell commands are attributed to the session (`sensor-shell.sh`); a session with a baseline and no recorded writes is not blocked by the Stop gate.
- `call-report`: more coach roles.
- Internal refactor, no change in what the tools print or return apart from the two entries below this one: `scripts/mutate`, `scripts/witness`, `scripts/memory_map.py` and the board skill's `gpb` no longer have a function over 150 lines; `solo-research.sh` shares the pipeline loop's stage checks, duration and tmux launch with `solo-dev.sh` through `solo-lib.sh`, so it now needs `solo-lib.sh` beside it.
- `solo-research.sh`: the final "all stages complete" test understands a glob check, as the loop above it and `solo-dev.sh` already did. Its two stages are checked by plain files, so nothing changes for them.
- `memory_map.py`: fewer file reads per run with `--audit`: the character count of each file is computed once instead of on every use.
- `scripts/run-tests`: `SOLO_TEST_JOBS=<n>` caps how many bats files run at once, for the pre-commit hook on a loaded machine. Unset, nothing changes.
- `solo-pipeline-status.sh`: a state file with no `pipeline:` line no longer makes the script exit 1 with no output; it draws the panel. The launchers always write that line.

## 1.104.0 — 2026-11-20

- New `call-report`: one router skill turns a finished supervox session into a typed `report.md` (recap, public-talk, client, official, interview, personal, discussion, negotiation; interpreter as a mode), every claim quoted with a timestamp, routed by call type, ending with one follow-up list.
- Live coach roles for `call-ru/en/tr` and `supervox`: `mediator`, `psych`, `negotiation` (pressure tactics flagged with the quoted line, boundary-holding replies), `off`.
- `supervox`: agent relabels speakers live through `speakers.json`; sessions feed a per-person voice dataset (`supervox voices name|rebuild|list`).

## 1.103.0 — 2026-11-19

- `humanize` 1.2.0: section 8, plain technical English for docs, READMEs, SKILL.md files and step lists (not marketing copy): one action per step, steps up to 20 words and descriptions up to 25, the condition before the command, the warning before the step it protects, a named actor and the imperative, verbs over noun forms, noun stacks of three words at most, no semicolons. Reasoning is not chopped into fragments and a real "might" stays. Adapted from ASD-STE100 and ste80-humanizer (MIT).

## 1.102.1 — 2026-11-18

- `talk` 1.3.1: the listening verdict on the local-vs-Cartesia clips (Cartesia sounded cleaner) next to the numbers.

## 1.102.0 — 2026-11-18

- `tts` 1.2.0: `cartesia_tts.py`, Cartesia Sonic as a mouth for `speak_server.py --model cartesia --cartesia-voice <id>` (stdlib HTTPS, one kept-alive connection, key from `CARTESIA_API_KEY` or the Keychain, language per sentence). The speaker writes wavs with the stdlib, so the API mouth never loads MLX.
- `talk` 1.3.0: `--tts cartesia`. Measured against local VoxCPM2 on the same five lines and cloned voice, on a loaded M5: first audio 0.66 s against 1.0-1.6 s idle (RTF 2.0-2.6 under that load), ready in 6 s, 1.9 GB for the whole process, 4 of 4 lines read back verbatim against 2 of 4. ASR stays local.

## 1.101.0 — 2026-11-18

- `talk` 1.2.0: attach mode for a session that is already open. A channel loads only at start, so `voice_channel.py --http 7799` runs the same loop as a local HTTP service: turns queue for `GET /next`, which `scripts/next.sh` long-polls as a Monitor source (re-arming every 30 minutes loses nothing), and the session answers with `POST /say`. Measured with a file as the mic: ready in 18 s, both turns delivered, 0.75 s lag. `talk.sh -c` brings back the current conversation with the channel when a restart is fine.

## 1.100.1 — 2026-11-18

- `talk` 1.1.1: voice is the headline, the screen the rest. `say` speaks whole sentences up to `--max-say` (120 characters, ~8 s) and drops the rest, telling the session how much it cut; the channel instructions ask for one or two phrases aloud and the details in the text reply. The first live session read whole paragraphs out.

## 1.100.0 — 2026-11-18

- `talk` 1.1.0: one process, `scripts/voice_channel.py`, is now the whole voice loop and plugs into Claude Code as a channel (MCP `notifications/claude/channel` in, `say` / `stop` / `listen` tools out): mic, Silero VAD, smart-turn after a 0.25 s pause, GigaAM v3 (Russian) or Parakeet v3 through onnx-asr, VoxCPM2 speech. End of speech to the session in 0.50-0.54 s, against 1.2 s of supervox's pause alone before. `scripts/talk.sh` starts the session with it. Half duplex by default (the mic is deaf while the agent speaks), `--barge-in` with headphones. The supervox route (`turns.py` + Monitor) stays for rooms supervox is already recording.
- `tts` 1.1.1: the Speaker pre-renders an acknowledgement (`--ack`) and reports `busy(tail)`, so a listener in the same process can ignore its echo.

## 1.99.0 — 2026-11-18

- `talk` (new): a voice conversation where the session is the brain. supervox transcribes, `scripts/turns.py` follows its stream and live WAV, drops the agent's own voice by word pairs against what was played, and asks smart-turn v3.2 (8 MB ONNX, ~40 ms) whether the person finished; the agent answers through `tts/scripts/speak_server.py`. smart-turn scored 11/12 on labelled real speech from pipecat's test set.
- `tts` 1.1.0: `scripts/speak_server.py`, a live mouth on localhost (`/say`, `/stop`, `/state`): model and reference encoded once, pieces of at most 80 chars played while the next is generated, first audio 1.0 s after the request. `tts_mlx.lowpass()` split out of `clean()`.

## 1.98.1 — 2026-11-18

- `reddit`: `scripts/search-posts.sh` reads the Arctic Shift mirror. Reddit's own JSON refuses anonymous clients since 2026 (403, a login redirect on old.reddit, 429 on RSS), so the script lists a subreddit's newest posts (up to 300, any window in hours) and matches the phrase locally; one retry on the mirror's 422 "slow down". Usage is now `<subreddit> [query] [hours]`.

## 1.98.0 — 2026-11-18

- New skill `tts` (`/solo:tts`): text to speech on the Apple GPU with voice cloning from a 10-60 s clip, the counterpart of `transcribe`. `scripts/tts_mlx.py` speaks a line, a whole voice-over script (by sentence, one file) or sample lines in several languages with VoxCPM2 4-bit (default), ZONOS3-Mini or a Russian stress-mark VoxCPM2; output is cleaned of model hiss (13-15 kHz low-pass + DeepFilterNet 3), joined in numpy and encoded once, with a free-memory guard. `scripts/denoise.py` cleans a reference clip; `scripts/convert_shtorm_ru.py` builds the Russian model for MLX (ranged resumable download with sha256, AudioVAE via a throwaway torch env, no remote tokenizer code). Gotchas measured: an ffmpeg `anullsrc` + `concat` join turns audio 8-bit, clones copy their reference's room and pauses.

## 1.97.0 — 2026-11-17

- New skill `macos-release`: Mac app outside the App Store, Developer ID signing, DMG, notarytool, staple, verify, Homebrew cask; `scripts/release-dmg.sh` prints the publish commands instead of running them.

## 1.96.0 — 2026-11-15

- `swarm` is now `deep-research` (`/solo:deep-research`). Any question, not only a startup idea: three researchers on angles picked for the question, plain subagents by default (agent teams optional), every claim with its source and date, and a check pass where the lead opens the sources the conclusion rests on and drops what they do not hold. The old name clashed with the swarm coding tool (github.com/fortunto2/swarm). Installed `solo-swarm` copies elsewhere (npx skills, ClawHub) stay until removed there.

## 1.95.1 — 2026-11-14

- `secret_guard.py filter`: stdin to stdout with secrets masked, for tools that store or forward text outside Claude (an orchestrator's notes, test output fed into the next agent's prompt, notifications). Same rules as the hooks; not switched off by `SECRET_GUARD=off`, since a caller relies on it.
- `kindle`: new `--untrusted` mode (also `KINDLE_UNTRUSTED=1`) for `convert` and `make`, for text someone else wrote: a file a chat member sent, a page from a URL, a book a model composed from such text. Before, `![](/abs/path)`, `<img src=/abs/path>`, `<link rel="attachment" href="file:///…">` and a YAML `cover-image:` pulled local files or localhost responses into the EPUB. Now raw HTML, images, metadata blocks and non-http links are stripped, pandoc runs with `--sandbox` under macOS `sandbox-exec` (no network, reads only the work dir, fails closed when `sandbox-exec` is missing), `--cover` is refused, and the file type is decided by content (a PNG named `x.md` is refused). Trusted use is unchanged.

## 1.95.0 — 2026-11-14

- New skill `kindle`: `convert` (md, txt, html, docx, fb2, epub, URL to Kindle-ready EPUB), `make` (chapter folder to book, e-ink images), `send` (Send-to-Kindle by e-mail through a gws-style wrapper or SMTP; approved-sender rule, dry-run, size/duplicate/daily-cap guards, audit log), `find` (Gutenberg, Standard Ebooks, Internet Archive public domain, Wikisource). Ships `scripts/kindle.py` and tests.
- New skill `mirror`: a weekly reflection built on a deterministic collector. It compares stated focus with what the data shows, counts creative blocks, leak and open loops, keeps a work-hours band and a week template, and reports whether your tools help or load you. Read-only; private details stay in your own config.
- New skill `music-reels-cut`: beat-synced vertical reels with 14 ffmpeg effects.
- Three read-only saved workflows ship with the plugin: `verify-claims`, `dream`, `log-review`.
- `transcribe`: two failure modes documented (accented English translated, a quiet voice dropped by VAD).
- `secret_guard`: an `sk-ant-` key is reported as one secret, not also as an OpenAI key.

## 1.94.0 — 2026-11-07

- New skill `gmail-cli`: read one or several Gmail/Workspace mailboxes from a coding agent with the `gws` CLI. Cloud project and Desktop OAuth client, one config dir and wrapper per mailbox, read-only login, drafts-only rule, and the Testing-mode 7-day `invalid_grant` fix (Branding requirements for Publish app). Ships `scripts/mail.py`.
- `youtube-channel`: the 7-day token bullet now lists the Branding requirements for Publish app.

## 1.93.1 — 2026-10-30

- `kaggle-gpu`: TPU v5e-8 measured: the probe never left `QUEUED` in 17+ hours, so the skill no longer presents it as usable for anything time-bound. Notes that a poller on a phone hotspot can mistake an SSL error for a failed kernel.

## 1.93.0 — 2026-10-29

- New skill `kaggle-gpu`: run a local folder on Kaggle's free 2x T4 / P100 / TPU v5e-8 as a private script kernel with one command (`scripts/kaggle-run.sh DIR ACCEL`), and get `/kaggle/working` back. Measured runtimes in the skill: the CPU runtime is 4 vCPU (about 1.6 Apple M5 cores), so it is for CUDA and training, not CPU jobs.

## 1.92.1 — 2026-10-28

- `prepush-clean-tree.sh`: `SOLO_PREPUSH_DIR=<path>` keeps one worktree at a stable path and moves it to each pushed sha (`checkout` + `clean -ffd`), so path-keyed build caches such as cargo's are reused instead of rebuilding the workspace on every push.

## 1.92.0 — 2026-10-28

- Stop gate scope: `sensor-edit.sh` records every Edit/Write/MultiEdit/NotebookEdit per session, and `sensor-stop.sh` verifies only the files this session wrote that are still changed. A parallel session's uncommitted files no longer block the turn; the receipt counts them. Shell-only writes are not attributed; a session with no recorded writes keeps the whole-tree behaviour.
- New `scripts/prepush-clean-tree.sh -- <cmd>`: a pre-push check runs on a detached worktree of each pushed sha, not on the working tree; ref-only deletions run nothing; `SOLO_PREPUSH_LINK` links untracked data dirs in.
- Principles: queue scripts call the project's gated tool instead of re-implementing its steps; one writing agent per repository (fetch and retry on a ref race); resume an agent stopped by a transient error instead of relaunching it.

## 1.91.0 — 2026-10-28

- New `hooks/irreversible_guard.py` (PreToolUse on Bash): force-push, remote branch deletes, recursive `rm` outside tmp/scratchpad/build dirs, `gh repo|release delete`, and regex lines from `.claude/irreversible-commands.txt` need a human. `ask` where a prompt is guaranteed, `deny` with a reason in `bypassPermissions`/`dontAsk`; override only from the session environment (`SOLO_ALLOW_DESTRUCTIVE=1`); every match logged to `~/.claude/solo/irreversible-guard.log`.
- `solo-verify` limits: a change over 1500 lines added+deleted (`SOLO_MAX_CHANGE_LINES`) prints SPLIT ADVISED; never fails.
- `build` 2.5.0: every acceptance criterion is mapped to the test that proves it, unproven ones listed by name; three rounds on one review finding, then a human. `review` 1.4.0: the same three-round rule.
- `video-edit` 1.0.5: verify media pipelines on at least one real captured file, not only synthetic sources.

## 1.90.1 — 2026-10-27

- `solo-verify`: the empty-suite message no longer claims the exit code would read green. Measured: pytest exits 5 on an empty suite and 2 on a collection error, `cargo test` and `go test` exit 0, so the receipt says the count decides, not the code. `docs/harness-sensors.md` corrected the same way, and its skill count is 57.

## 1.90.0 — 2026-10-27

- `build` 2.4.0, `setup` 2.2.0, `init` 2.2.0, `dev-principles`: who owns the test decides the cycle. Red-green-refactor stays for tests a human wrote or approved, or that come from a contract or acceptance examples. When the agent owns the test, the default is design first (data model, edge cases, contracts), then code and tests together at agreed seams, then a mutation check on changed business logic per phase (mutmut, Stryker, cargo-mutants; one hand-broken line when none is installed). Böckeler's eval (martinfowler.com, Aug 2026) found agent-run TDD cost 2.96x to 8.5x the tokens with no better mutation scores or design, and agents skipped or faked the red step. "A test that has never been red proves nothing" is gone: a red the agent watched proves only that it ran the test.

## 1.89.0 — 2026-10-27

- `content-gen` 1.3.0: a mode for posts from a published write-up. Each channel is rewritten from its own contract (voice, audience, limits, link placement, mechanics), every number comes from the source post, one UTM-tagged link per channel, and a project's gated contract tool (brief → draft until the gates pass, skip only with a reason) is used when it exists. Triggers: "posts from this article", "repurpose this post", "посты из статьи".

## 1.88.0 — 2026-10-27

- `hackathon` 1.4.0: talks, panels and festivals filmed around an event get a post too, with the recording as its spine: the full video near the top with chapter links, a timestamp on every point, public shorts next to the point they make, claims attributed and predictions marked, misheard names corrected only against a second source and fixed in the uploaded subtitles as well. Drafts written by parallel agents stay unpublished until reviewed, because a build that collects every published page ships a half-written one the moment anything else is published.

## 1.87.2 — 2026-10-27

- `hackathon` 1.3.2: post, repo and video link to each other. The post shows repo, demo and video at the top (a repo only when public); the README gets a `Write-up:` line under its tagline and the homepage field; the video description gets one after its first paragraph. Every link is checked for HTTP 200 before it goes into a copy nobody re-reads.

## 1.87.1 — 2026-10-26

- `hackathon` 1.3.1: photos get their EXIF orientation applied before metadata is stripped. Saving without EXIF also drops the rotation tag, so an iPhone HEIC (orientation 4 on a front-camera selfie) went live upside down. Open the final file and look at it before publishing.

## 1.87.0 — 2026-10-26

- `hackathon` 1.3.0: stage 08 starts with "one home for the event". Every event gets one post on the user's own site as the canonical record, and the photos (metadata stripped, selfies un-mirrored), the demo video (uploaded to the user's channel and embedded), the deck PDF, stage slide frames and the live/repo/Devpost/store links are put in place before writing. Social posts are derived from the published post later, as a separate step. Event-date field set to the event's first day where the site has one.

## 1.86.0 — 2026-10-26

- `hackathon` 1.2.0: the report format opens with a hook (lede with the sharpest finding, "The short version") and a per-project scorecard (strong / unproven), and moves the method note to the end. The old template put a paragraph on sources second, so every report opened with how it was recorded. Scorecard rules: critique the work, not people; cite something checkable; judges never publish scores or deliberation.

## 1.85.0 — 2026-10-26

- Analytics default is now [superduper-analytics](https://github.com/fortunto2/superduper-analytics) (self-hosted, cookieless, on Cloudflare) instead of PostHog, in all 10 stack templates, `dev-principles.md` and the README. Stacks get a separate `errors:` field with what each platform really offers and no third-party SDK: App Store Connect crashes + MetricKit, Play Console Android vitals, Workers Logs / `wrangler tail`, Vercel/Supabase/Docker logs. iOS stacks name the SuperDuperAnalytics SPM package; Android, KMP and Python have no client, so they say "POST events to the ingest endpoint" instead of an invented SDK.
- `metrics-track` 1.3.0: funnel and snippets rewritten for `sda.js`, the Swift package and the raw ingest POST; no `identify()` (the funnel is aggregate: counter for visits and store clicks, store campaign reports for installs and purchases); reading via `seo traffic`, `seo conversion`, `seo retention`; legacy Google Analytics only through `seo ga`.
- `deploy` 1.2.2, `legal` 1.0.1, `launch` 1.0.1, `ios-dev` 2.0.3: the PostHog lines point at superduper-analytics (legal: cookieless counter on Cloudflare, App Privacy answers, no ATT).

## 1.84.1 — 2026-10-26

- `video-edit`: check the link before a long upload. A phone hotspot (macOS gateway `172.20.10.1` for iOS, `192.168.43.1` for Android) is metered: hold large uploads and cloud archiving until the user allows them, and make the upload script refuse. Upload sockets need a timeout, or a connection that died during sleep hangs at 0 B/s with retries never firing.

## 1.84.0 — 2026-10-26

- `landing-gen` 1.2.0: SKILL.md is now a router over five stage references. `intake.md` asks the gaps in one batch and picks a layout type (A-E, E = app page); `copy-sections.md` gives the section order, A/B headlines and a sample-vs-shipped rule (`[SAMPLE]` on invented content, never on a live page); `layout-type-spacing.md` holds one tokens block (Tailwind 4 `@theme`), five-step type scale, one spacing scale, nested radius, motion with a reveal that does not hide content when JS is off; `ship.md` covers JSON-LD with sourced Offers only, robots Content-Signals, llms.txt, a real 404, the cookieless superduper-analytics counter with CTA events, forms and legal; `anti-patterns.md` adds a grep gate checked on planted bad and clean fixtures. Structure and visual rules adapted from elayadesign/ai-design-skills `landing-page-design` (MIT, see THIRD-PARTY.md). New triggers: "сделай лендинг", "landing page design", "сверстай лендинг", "лендинг для приложения".

## 1.83.3 — 2026-10-26

- `video-edit`: an outro on a camera's 10-bit HEVC film without re-encoding it: card in the film's bit depth, and a join through MPEG-TS (concat demuxer, `hev1`) when the mp4 seam fails. Measured on a 48-min DJI talk: clean seam, bit-identical film frames, where the old fallback re-encoded to 1.4 Mbit/s. Also: a seam check that parses PSNR under `-v error` can never pass.

## 1.83.2 — 2026-10-26

- `video-edit`: the copy-first recipe ends its audio chain with `asetpts=N/SR/TB`; without it `loudnorm` left a 0.075 s timestamp drift that platforms play as silence.

## 1.83.1 — 2026-10-26

- `ios-dev`: XcodeBuildMCP as one local plugin enabled per project, replacing "keep one `.mcp.json`". Per-repo copies drifted (five without the `mcp` subcommand, exiting on start; three pending approval) and a user-scope entry put 44 iOS tools into every session.

## 1.83.0 — 2026-10-26

- New `hackathon`: one skill for working a hackathon and writing it up, research first. SKILL.md is a router; one reference per stage (01 event rules, judges and mentors with confirmed/probable/unconfirmed labels · 02 scout mode: winners of Devpost hackathons you did not attend, plus a cross-hackathon roll-up · 03 build · 04 live capture with supervox and a PTZ camera on the slides · 05 GitHub hunt by creation date and stack keywords · 06 gallery survey format · 07 pitch · 08 report, hub page, privacy pass). `scripts/devpost.py` walks a Devpost gallery through curl (WebFetch and urllib get 403): winners first, prizes verbatim, Built With, links, story; checked live on Cal Hacks 12.0 (102 winners) and on a gallery with no winners announced (0), plus 6 offline parser tests on copied markup. Rule throughout: no claim without an opened source, "not stated" otherwise.

## 1.82.1 — 2026-10-26

- `video-edit`: "Copy first, encode only what changed" in `references/delivery.md`. A full recording, a trim, a muted line, loudness and an outro need no picture re-encode: copy the video stream, process only the audio, concat the outro. Measured on the same SD card: stream copy 4.4x realtime against 1.2x for an HEVC 1440p re-encode. Upload each file as soon as it is ready.

## 1.82.0 — 2026-10-25

- `secret_guard` hook (new): credentials stay out of the conversation. PostToolUse on every tool masks keys in the output as `[REDACTED:<rule> len=N id=<sha8>]` before the model sees them (Read, Bash, Grep, MCP alike; the output keeps its structure). PreToolUse refuses a Write/Edit that would write a marker over the real secret. UserPromptSubmit blocks a prompt with a pasted key and moves the value to `~/.claude/secrets/<project>.env` (0600). `audit` lists secrets already in transcripts without values; `scrub` rewrites old transcripts, needed because Claude Code echoes a blocked prompt into the transcript as "Original prompt". Verified end to end with `claude -p`: the key was in neither the answer nor the transcript. 20 ms per tool call, 90 ms on 1 MB. Off: `SECRET_GUARD=off`.
- Stop gate: a session that changed nothing is not blocked on a tree that was already dirty or red (`sensor-baseline.sh` at SessionStart).

## 1.81.1 — 2026-10-25

- `transcribe`: both scripts pin `av<19`. PyAV 19 removed `metadata_errors`, which faster-whisper 1.2.1 still passes, so a clean `uv run` failed on the first real file while `--help` worked. Checked from an empty uv cache on both paths.

## 1.81.0 — 2026-10-25

- New `video-edit`: footage to a film with the agent as editor. Editorial rules (cutaways that match
  the words, never over moving lips, hand-picked hook, scenes not best phrases), an eyes-before-render
  pass, and `references/sound.md` + `references/delivery.md` with ffmpeg recipes each re-run on a
  test clip. Found while checking them: Homebrew's default `ffmpeg` has neither `ass` nor `drawtext`;
  a concat-copy outro with a 48 vs 44.1 kHz card came out 8.71 s instead of 8.0 with no error.
- New `transcribe` (was a personal skill): mlx-whisper large-v3 on the Apple GPU as the default on a
  Mac (38-min talk in 8.7 min), language per silence-split chunk, `--words` writes word timings for
  editing. PEP 723 headers, so `uv run` needs no venv; Python pinned `<3.14`.
- New `stem-split` (was a personal skill): Demucs with `-d mps`. Measured 60 s of music in 8.3 s vs
  15.7 s on CPU, stems equal to 0.1 dB. The old text said the Mac was CPU-only.

## 1.80.0 — 2026-10-24

- Stop gate: whole-suite sensors (`pytest`, `cargo test`, `clippy`, `tsc`) run only
  when the change has a file or manifest of their language; otherwise they are
  not-applicable with that reason. Measured on a repo with Cargo.toml and
  pyproject.toml: a `.jpg`/`.yml` change ran cargo test (138 s) and pytest (96 s)
  every turn against the 120 s gate, 325 timeouts in three weeks, no verdict. Now
  0.36 s. Published promises in `rules/harness-sensors.md` changed accordingly.

## 1.79.2 — 2026-10-24

- `swiftui-design-system/references/apple-xcode-skills.md`: install Apple's skills
  and Xcode's MCP server as the plugin Xcode 27.1 exports
  (`xcrun agent plugin path --plugin-format claude`), scoped per project.

## 1.79.1 — 2026-10-24

- `swiftui-design-system` hands SwiftUI correctness to Apple's `swiftui-specialist`
  (bundled with Xcode 27, supersedes training) instead of a third-party skill.

## 1.79.0 — 2026-10-24

- New skill `skill-shelf`: usage per skill from session transcripts, shelve the
  unused to `~/.claude/skills-archive/` with origin and reason, `list` and `restore`
  on demand. Documents the switches for skills that are not files:
  `enabledPlugins`, `syncClaudeAiPlugins`, `syncClaudeAiSkills`. Measured on one
  machine: 198 visible skills → 92 after a pruning pass.
- `make plugin-publish` works again: it expanded `${CLAUDE_CONFIG_DIR:-…}` in make
  instead of the shell, and its `install` was a no-op on an installed plugin.

## 1.78.0 — 2026-10-24

- `idea-validator` agent removed: it preloaded two skills that do not exist
  (`validate-idea`, `apply-stream`) and duplicated `/validate`. Use `/solo:validate`.
- `researcher` agent now preloads `solo:solo-research` (was the missing
  `deep-research`, so it started with no procedure at all).
- Ships 1.77.0's changes, which were pushed without a version bump.

## 1.77.0 — 2026-10-22

- One version number: `plugin.json` is the source, `marketplace.json` and
  `pyproject.toml` follow it, `scripts/check-version` (run by `make doctor`) refuses
  drift. Before this the repo carried 1.77.0 / 1.25.0 / 1.20.0 / 1.22.0 at once.
- `rules/routing.md` no longer carries the Signal → Route table. Prompt-shape routing
  is done by the profile's `UserPromptSubmit` hook (harness-core); the rule keeps the
  directory markers and the pipeline order.
- `rules/skills.md` keeps only the current rules; the incident history moved to
  `docs/harness-case-log.md`.
- The SessionStart echo no longer claims a version or a hand-picked skill list.
- New skills since 1.71: `creator-growth`, `paper`, `open-dataset`, `youtube-channel`.
- Stop gate: an UNKNOWN on unchanged files blocks once, not every turn.
- `ios-release`: face data triggers an App Review 2.1 information request.
