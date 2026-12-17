// Runs harness/bin/director (the single source of every number and every action on the board) and
// asks Orca for what only Orca knows: the focused workspace, its sessions, and their tabs.
import { execFile } from 'node:child_process'
import { appendFileSync, existsSync, mkdirSync } from 'node:fs'
import { homedir } from 'node:os'
import type { OrcaWorkerApi } from 'orca/worker'
import type {
  Backlog,
  Board,
  Links,
  ViewLoop,
  Analytics,
  RawViewLoop,
  RawRun,
  LastRun,
  MailGroup,
  MailList,
  MailMessage,
  MailRow,
  Mailroom,
  ChatClose,
  Note,
  Stats,
  Done,
  Here,
  RawTopic,
  Scope,
  Session,
  SoloSaid,
  Snapshot,
  Weight
} from './protocol'

const KEY = 'board'

function run(file: string, args: string[], input?: string): Promise<{ out: string; err: string; code: number }> {
  return new Promise((resolve) => {
    const child = execFile(file, args, { timeout: 110_000, maxBuffer: 8 << 20 }, (error, out, err) =>
      resolve({
        out: String(out),
        err: String(err),
        code: error ? Number(error.code) || 1 : 0
      })
    )
    if (input !== undefined) child.stdin?.end(input)
  })
}

/** The director executable: a script with a shebang, or a name on PATH. */
async function directorPath(orca: OrcaWorkerApi): Promise<string> {
  const set = await orca.settings.get('director')
  const p = typeof set === 'string' && set.trim() ? set.trim() : 'director'
  return p.startsWith('~/') ? homedir() + p.slice(1) : p
}

/** The project that holds the director CLI is the centre of the portfolio: it heads every list. */
let centre: Promise<string | null> | undefined
function centrePath(orca: OrcaWorkerApi): Promise<string | null> {
  centre ??= directorPath(orca)
    .then((p) => run('sh', ['-c', 'realpath "$(command -v "$1")"', 'sh', p]))
    .then((r) => (r.code === 0 ? r.out.trim() : null))
    .catch(() => null)
  return centre
}

async function director(orca: OrcaWorkerApi, ...args: string[]): Promise<{ out: string; err: string; code: number }> {
  return run(await directorPath(orca), args)
}

const message = (e: unknown): string => (e instanceof Error ? e.message : String(e))
const fail = (e: unknown): Done => ({ ok: false, error: message(e) })
/** A path as a person reads it: from the home folder. */
const tilde = (p: string): string => (p.startsWith(homedir()) ? '~' + p.slice(homedir().length) : p)
/** Each project's colour, numbered in the order projects were first seen and keyed by the project's
 *  own checkout from the home folder. A file, not plugin storage, so a shell status line can paint
 *  the same hue: it is the one place the colours are decided. */
const COLOURS = `${homedir()}/.local/state/director/colours.json`
// What he opens and reads in the panel, one line each, for the loop that improves the panel
// (`director usage` reads it). Never blocks a request: a failed write is dropped.
const PANEL_LOG = `${homedir()}/.local/state/director/panel.jsonl`
function logEvent(e: Record<string, unknown>): void {
  try {
    mkdirSync(`${homedir()}/.local/state/director`, { recursive: true })
    appendFileSync(PANEL_LOG, JSON.stringify({ at: new Date().toISOString(), ...e }) + '\n')
  } catch {
    // a log line is not worth an error
  }
}
async function colours(roots: string[]): Promise<Record<string, number>> {
  const r = await run('cat', [COLOURS])
  let m: Record<string, number> = {}
  try {
    m = r.code === 0 ? JSON.parse(r.out) : {}
  } catch {
    m = {}
  }
  const fresh = [...new Set(roots)].filter((p) => p && !(p in m))
  for (const p of fresh) m[p] = Object.keys(m).length
  if (fresh.length) await run('sh', ['-c', 'mkdir -p "$(dirname "$1")" && cat > "$1"', 'sh', COLOURS], JSON.stringify(m, null, 1))
  return m
}

/** The last `director weight` answer, kept in memory; refreshed at most every 20 s, one read at a time. */
let weights: Record<string, Weight> = {}
let weighing: Promise<void> | null = null
let weighedAt = 0
function refreshWeights(orca: OrcaWorkerApi, ids: string[]): Promise<void> {
  if (weighing || Date.now() - weighedAt < 20_000) return weighing ?? Promise.resolve()
  weighing = director(orca, 'weight', ...ids)
    .then((r) => {
      if (r.code === 0) weights = JSON.parse(r.out)
    })
    .catch(() => {})
    .finally(() => {
      weighedAt = Date.now()
      weighing = null
    })
  return weighing
}

const lastLine = (s: string): string => s.trim().split('\n').pop() || ''
const done = (r: { out: string; err: string; code: number }): Done =>
  r.code === 0
    ? { ok: true }
    : {
        ok: false,
        error: lastLine(r.err) || lastLine(r.out) || `exit ${r.code}`
      }

async function cached(orca: OrcaWorkerApi): Promise<Snapshot> {
  const v = (await orca.storage.get(KEY)) as Snapshot | null
  return v ?? { board: null, at: null, error: null }
}

async function refresh(orca: OrcaWorkerApi): Promise<Snapshot> {
  const r = await director(orca, '--json')
  let snap: Snapshot
  try {
    if (r.code !== 0) throw new Error(done(r).error)
    snap = { board: JSON.parse(r.out) as Board, at: Date.now(), error: null }
  } catch (e) {
    snap = { ...(await cached(orca)), error: message(e) } // keep the last good board
  }
  await orca.storage.set(KEY, snap)
  orca.panels.post('board.changed', snap)
  return snap
}

/** The registry's open topics for the Backlog view, each placed in its project (the checkout whose
 *  folder name matches the topic's proj, else the centre) with that project's colour, and with the
 *  live chat that worked on it, if one is open. */
async function backlog(orca: OrcaWorkerApi): Promise<Backlog> {
  const [r, { workspaces: all }, { projects }, centre] = await Promise.all([
    director(orca, 'backlog'),
    orca.host.call('workspace.list', { includeStatus: true }),
    orca.host.call('project.list').catch(() => ({ projects: [] })),
    centrePath(orca)
  ])
  if (r.code !== 0) return { topics: [], error: done(r).error ?? 'director backlog failed' }
  const raw = JSON.parse(r.out) as RawTopic[]
  const workspaces = folderNames(all, projects)
  const checkouts = workspaces.filter((w) => w.root === w.path)
  const home = checkouts.filter((w) => centre && under(centre, w.path)).sort((a, b) => b.path.length - a.path.length)[0]
  // A proj that is no checkout (personal-brand, home, money) is its own group, started in the centre.
  const place = (proj: string) => (proj ? checkouts.find((w) => w.name.split('/').includes(proj) || w.path.endsWith(`/${proj}`)) : home)
  const live = await liveTabs(
    orca,
    workspaces.filter((w) => (w.status?.terminalCount ?? 1) > 0).map((w) => w.id)
  )
  const byPath = new Map<string, string>()
  for (const [sid, tab] of live) {
    const p = workspaces.find((w) => w.id === tab.workspaceId)?.path
    if (p) byPath.set(p, sid)
  }
  const placed = raw.map((t) => ({ t, w: place(t.proj) }))
  const nums = await colours(placed.map(({ w }) => tilde(w?.path ?? '')))
  const topics = placed.map(({ t, w }) => {
    // Its chat: a live session it lists, else a live tab in a worktree linked to it (Start links one).
    const sid = t.sessions.find((s) => live.has(s)) ?? t.paths.map((p) => byPath.get(p)).find(Boolean)
    const tab = sid ? live.get(sid) : undefined
    return {
      ...t,
      project: w?.name ?? t.proj,
      root: w?.path ?? home?.path ?? null,
      ...(w && tilde(w.path) in nums ? { colour: nums[tilde(w.path)] } : {}),
      ...(sid && tab ? { chat: { sessionId: sid, workspaceId: tab.workspaceId, terminalId: tab.terminalId } } : {})
    }
  })
  return { topics, error: null }
}

async function here(orca: OrcaWorkerApi, scope: Scope): Promise<Here> {
  const empty: Here = {
    workspaceId: null,
    path: null,
    worktree: null,
    where: null,
    parent: null,
    above: [],
    home: null,
    topic: null,
    topics: [],
    sessions: []
  }
  const ctx = await orca.host.call('workspace.readContext')
  if (!ctx?.workspaceId) return empty
  const [{ workspaces: all }, { projects }] = await Promise.all([
    orca.host.call('workspace.list', { includeStatus: true }),
    orca.host.call('project.list').catch(() => ({ projects: [] }))
  ])
  const workspaces = folderNames(all, projects)
  const byId = new Map(workspaces.map((w) => [w.id, w]))
  const ws = byId.get(ctx.workspaceId)
  const above = ws ? parents(ws, workspaces, projects) : []
  const cli = await centrePath(orca)
  const home =
    (cli &&
      workspaces
        .filter((w) => under(cli, w.path))
        .sort((a, b) => b.path.length - a.path.length)[0]
        ?.name.split(' · ')[0]) ||
    null
  const inScope = [
    ...new Set([
      ...(scope === 'Workspace'
        ? [ctx.workspaceId]
        : scope === 'Project'
          ? workspaces.filter((w) => ws?.projectId && w.projectId === ws.projectId).map((w) => w.id)
          : workspaces.map((w) => w.id)),
      ...above
    ])
  ]
  // Only workspaces with a terminal can hold a tab: one agents.list each, not one per workspace.
  const live = await liveTabs(
    orca,
    inScope.filter((id) => (byId.get(id)?.status?.terminalCount ?? 1) > 0)
  )
  const ids = [...live].filter(([, t]) => t.workspaceId === ctx.workspaceId).map(([id]) => id)
  const [r, list, snap] = await Promise.all([
    ws ? director(orca, 'here', ws.path, '--sessions', ids.join(',')) : null,
    listSessions(orca, scope, ctx.workspaceId, inScope, byId, live),
    cached(orca)
  ])
  const info = r && r.code === 0 ? JSON.parse(r.out) : {}
  const marked = markRuns(list, snap.board, byId)
  const own = tilde(ws?.root ?? ws?.path ?? '')
  const open = marked.filter((s) => s.terminalId).map((s) => s.sessionId)
  // Loads are read in the background and shown from the last read: here.get never waits on them.
  if (open.length) void refreshWeights(orca, open)
  const nums = await colours([own, ...marked.map((s) => s.root ?? '')])
  const sessions = marked.map((s) => ({
    ...s,
    ...(s.root && s.root in nums ? { colour: nums[s.root] } : {}),
    ...(weights[s.sessionId] ? { weight: weights[s.sessionId] } : {})
  }))
  return {
    ...empty,
    ...info,
    workspaceId: ctx.workspaceId,
    path: ws?.path ?? null,
    worktree: info.worktree ?? ctx.displayName,
    where: ws?.name ?? null,
    above,
    home,
    ...(own in nums ? { colour: nums[own] } : {}),
    sessions,
    ...(snap.board?.views ? { views: snap.board.views } : {}),
    ...(r && r.code !== 0 ? { error: lastLine(r.err) } : {})
  }
}

type Ws = {
  id: string
  name: string
  path: string
  projectId?: string | null
  branch: string | null
}
type Project = { id: string; name: string; path: string }

const under = (path: string, dir: string) => path.startsWith(dir.endsWith('/') ? dir : `${dir}/`)

/** Names a workspace by its folder, not its branch ("main" says nothing): a checkout nested in another
 *  workspace's folder is "outer/inner", a worktree is "<its project's checkout> · <worktree>". */
function folderNames<W extends Ws>(all: W[], projects: Project[]): (W & { root: string })[] {
  const checkouts = all.filter((w) => !projects.some((p) => p.id === w.projectId && p.path !== w.path))
  const folder = (path: string): string => {
    const outer = checkouts.filter((c) => under(path, c.path)).sort((a, b) => b.path.length - a.path.length)[0]
    const base = path.split('/').filter(Boolean).pop() ?? path
    return outer ? `${folder(outer.path)}/${base}` : base
  }
  return all.map((w) => {
    const root = projects.find((p) => p.id === w.projectId)
    const worktree = root && root.path !== w.path
    return { ...w, name: worktree ? `${folder(root.path)} · ${w.name}` : folder(w.path), root: root?.path ?? w.path }
  })
}

/** The workspaces whose folders hold this one: a session started a level up works on it too. A
 *  worktree's parents are its project's checkout and that checkout's own parents. */
function parents(ws: Ws, all: Ws[], projects: Project[]): string[] {
  const root = projects.find((p) => p.id === ws.projectId && p.path !== ws.path)
  const path = root?.path ?? ws.path
  return all.filter((w) => w.id !== ws.id && (w.path === root?.path || under(path, w.path))).map((w) => w.id)
}

/** A session title is often the start of its first message: drop tags and ids, keep words. */
function cleanTitle(t: string): string {
  const s = t
    .replace(/<[^>]*>/g, ' ')
    .replace(/^[#\s]+/, '')
    .replace(/\s+/g, ' ')
    .trim()
  return /^claude [0-9a-f]{8}$/i.test(s) || !s ? '' : s
}

/** How many sessions each scope shows: per workspace, so each one is a short group, and how far back
 *  (older sessions only in their own workspace). */
const LIMITS: Record<Scope, { fetch: number; perWs: number; days: number }> = {
  Workspace: { fetch: 12, perWs: 12, days: 0 },
  Project: { fetch: 4, perWs: 4, days: 1 },
  All: { fetch: 200, perWs: 3, days: 1 }
}
const MAX_SESSIONS = 24

type Live = Map<string, { workspaceId: string; terminalId: string; state: Session['state'] }>

/** Which session runs in which open tab. agents.list does not name a tab's workspace, so it is asked
 *  once per workspace (in-process calls, milliseconds each). */
async function liveTabs(orca: OrcaWorkerApi, workspaceIds: string[]): Promise<Live> {
  const live: Live = new Map()
  const lists = await Promise.all(
    workspaceIds.map((id) =>
      orca.host
        .call('agents.list', { workspaceId: id })
        .then((r) => [id, r.agents] as const)
        .catch(() => [id, []] as const)
    )
  )
  for (const [workspaceId, agents] of lists)
    for (const a of agents)
      if (a.sessionId && a.terminalId) live.set(a.sessionId, { workspaceId, terminalId: a.terminalId, state: a.state })
  return live
}

/** Sessions of one workspace, of every workspace of its project, or of all, newest first. A session
 *  open in a tab belongs to that tab's workspace, wherever it started (a resumed chat moves). */
async function listSessions(
  orca: OrcaWorkerApi,
  scope: Scope,
  workspaceId: string,
  inScope: string[],
  byId: Map<string, Ws & { root?: string }>,
  live: Live
): Promise<Session[]> {
  const call = (p: { workspaceId?: string; limit: number }) =>
    orca.host
      .call('agent.listSessions', p)
      .then((r) => r.sessions)
      .catch(() => [])
  const lim = LIMITS[scope]
  let rows: Awaited<ReturnType<typeof call>>
  // One call per worktree: the project's newest sessions among everyone's would miss quiet worktrees.
  if (scope !== 'All') rows = (await Promise.all(inScope.map((id) => call({ workspaceId: id, limit: lim.fetch })))).flat()
  else rows = await call({ limit: lim.fetch })
  // A chat open here but started elsewhere is not in its workspace's list: fetch it from everyone's.
  if ([...live.keys()].some((id) => !rows.some((s) => s.sessionId === id))) {
    const known = new Set(rows.map((s) => s.sessionId))
    rows = [...rows, ...(await call({ limit: 200 })).filter((s) => live.has(s.sessionId) && !known.has(s.sessionId))]
  }
  const scoped = new Set(inScope)
  const per = new Map<string, number>()
  const seen = new Set<string>()
  const since = lim.days ? Date.now() - lim.days * 86_400_000 : 0
  return (
    rows
      .map((s) => {
        const tab = live.get(s.sessionId)
        return {
          ...s,
          workspaceId: tab?.workspaceId ?? s.workspaceId,
          terminalId: tab?.terminalId,
          state: tab?.state,
          title: cleanTitle(s.title) || `${s.agent} session`
        }
      })
      // Open tabs only (Rustam, 2026-12-12: a chat closed in Orca is done with; a pin resumes one), and of
      // those the last day, unless it works or waits on him now or sits in the focused workspace.
      .filter((s) => s.terminalId && (s.updatedAt >= since || s.state !== 'done' || s.workspaceId === workspaceId))
      .filter((s) => scope === 'All' || scoped.has(s.workspaceId ?? ''))
      .sort((x, y) => Number(!!y.terminalId) - Number(!!x.terminalId) || y.updatedAt - x.updatedAt)
      .filter((s) => {
        // A resumed chat starts a new session with the same first message: show it once, the open or newest one.
        const k = s.workspaceId ?? ''
        if (seen.has(`${k}\n${s.title}`)) return false
        seen.add(`${k}\n${s.title}`)
        per.set(k, (per.get(k) ?? 0) + 1)
        return (per.get(k) ?? 0) <= lim.perWs
      })
      .slice(0, MAX_SESSIONS)
      .sort((x, y) => y.updatedAt - x.updatedAt)
      .map((s) => ({
        sessionId: s.sessionId,
        agent: s.agent,
        title: s.title,
        workspaceId: s.workspaceId,
        ...(s.terminalId ? { terminalId: s.terminalId, state: s.state } : {}), // undefined is not JSON
        where: (s.workspaceId && byId.get(s.workspaceId)?.name) || s.branch || '',
        folder: tilde(byId.get(s.workspaceId ?? '')?.path ?? ''),
        root: tilde(byId.get(s.workspaceId ?? '')?.root ?? ''),
        updatedAt: s.updatedAt,
        ...(s.createdAt ? { createdAt: s.createdAt } : {}),
        running: s.running || !!s.terminalId
      }))
  )
}

/** Marks the sessions an automation run started, by the windows the board gives. */
function markRuns(list: Session[], board: Board | null, byId: Map<string, Ws & { path?: string }>): Session[] {
  const starts = board?.run_starts ?? []
  // A run's own tab is the surest mark: a run may resume an older session, so its start time misses.
  const byTab = new Map((board?.runs ?? []).flatMap((g) => g.tabs.map((x) => [x.handle, g.name] as const)))
  return list.map((s) => {
    const own = s.terminalId ? byTab.get(s.terminalId) : undefined
    if (own) return { ...s, automation: own }
    const path = s.workspaceId ? byId.get(s.workspaceId)?.path : undefined
    const hit = starts.find((r) => !!path && r.path === path && (s.createdAt ?? 0) >= r.from && (s.createdAt ?? 0) <= r.to)
    return hit ? { ...s, automation: hit.automation } : s
  })
}

const cli = async (...args: string[]): Promise<Done> => done(await run('orca', [...args, '--json']))

export default function activate(orca: OrcaWorkerApi): void {
  // --- sections: each view's own chats and loops -------------------------------------------------
  // A chat belongs to a view when the panel started it there (tagged by its tab) or an automation of that
  // view ran it; a loop belongs by what its prompt names (Rustam, 2026-12-12: "the open chats of the wiki,
  // brain, mail and analytics, and their loop's last run, on top of each").
  const SECTION_PROMPT: Record<string, RegExp> = {
    Wiki: /\bwiki\b/i,
    Brain: /dream\.md|retro\.md|\bbrain\b/i,
    Mail: /mailroom|dkim|inbox-sweep|solomail/i,
    Analytics: /analytics|feedback-loop/i
  }
  const tagTab = async (terminalId: string, section: string): Promise<void> => {
    const tags = ((await orca.storage.get('section.tabs')) as Record<string, string> | undefined) ?? {}
    await orca.storage.set('section.tabs', { ...tags, [terminalId]: section })
  }
  let loops: { at: number; list: ViewLoop[] } = { at: 0, list: [] }
  const allLoops = async (): Promise<ViewLoop[]> => {
    if (Date.now() - loops.at < 60_000) return loops.list
    const r = await run('orca', ['automations', 'list', '--json'])
    try {
      const d = JSON.parse(r.out) as { result: { automations?: RawViewLoop[] } | RawViewLoop[] }
      const raw = Array.isArray(d.result) ? d.result : (d.result.automations ?? [])
      loops = {
        at: Date.now(),
        list: raw.map((a) => ({
          id: a.id,
          name: a.name,
          enabled: a.enabled,
          lastRunAt: a.lastRunAt ?? null,
          nextRunAt: a.nextRunAt ?? null,
          sections: Object.keys(SECTION_PROMPT).filter((s) => SECTION_PROMPT[s].test(a.prompt)),
          bets: /analytics-loop/.test(a.prompt) ? 'analytics' : /feedback-loop/.test(a.prompt) ? 'life2film' : null,
          // The file the prompt runs ("Program: <path>"), to read what the loop does.
          program: /(\/[^\s]+\.md)\b/.exec(a.prompt)?.[1] ?? null
        }))
      }
    } catch {
      /* keep the last */
    }
    return loops.list
  }
  // A loop's last runs: what each said, what it cost, its Claude session to open.
  const runsOf = async (id: string, limit: number): Promise<LastRun[]> => {
    const r = await run('orca', ['automations', 'runs', '--id', id, '--limit', String(limit), '--json'])
    try {
      const d = JSON.parse(r.out) as { result: { runs?: RawRun[] } | RawRun[] }
      return (Array.isArray(d.result) ? d.result : (d.result.runs ?? [])).map((x) => ({
        status: x.status,
        at: x.startedAt ?? x.createdAt,
        output: x.outputSnapshot?.content?.slice(0, 8000) ?? '',
        sessionId: x.usage?.providerSessionId ?? null,
        workspaceId: x.workspaceId ?? null,
        cost: x.usage?.estimatedCostUsd ?? null
      }))
    } catch {
      return []
    }
  }
  // Every loop with its last five runs and the ledger of bets it keeps, if any; a minute's cache.
  let loopsCache: { at: number; value: ViewLoop[] } = { at: 0, value: [] }
  orca.panels.handle('loops.get', async () => {
    if (loopsCache.value.length && Date.now() - loopsCache.at < 60_000) return loopsCache.value
    const [all, snap] = await Promise.all([allLoops(), refresh(orca)])
    const tabs = new Map((snap.board?.runs ?? []).map((g) => [g.automation_id, g]))
    const value = await Promise.all(all.map(async (l) => ({ ...l, runs: await runsOf(l.id, 5), open: tabs.get(l.id) ?? null })))
    loopsCache = { at: Date.now(), value }
    return value
  })
  orca.panels.handle('section.get', async ({ section }) => {
    try {
      const found = (await allLoops()).filter((l) => l.sections.includes(section))
      const mine = await Promise.all(found.map(async (l) => ({ ...l, last: (await runsOf(l.id, 1))[0] })))
      const names = new Set(mine.map((l) => l.name))
      const runIds = new Set(mine.map((l) => l.last?.sessionId).filter(Boolean))
      const tags = ((await orca.storage.get('section.tabs')) as Record<string, string> | undefined) ?? {}
      const h = await here(orca, 'All')
      const chats = h.sessions.filter(
        (s) =>
          runIds.has(s.sessionId) || (!!s.terminalId && ((!!s.automation && names.has(s.automation)) || tags[s.terminalId] === section))
      )
      return { loops: mine, chats, error: null }
    } catch (e) {
      return { loops: [], chats: [], error: message(e) }
    }
  })
  // Analytics: the loop's own summary (director analytics), read at most every two minutes.
  let analyticsCache: { at: number; value: Analytics | null } = { at: 0, value: null }
  orca.panels.handle('analytics.get', async () => {
    if (analyticsCache.value && Date.now() - analyticsCache.at < 120_000) return analyticsCache.value
    const r = await director(orca, 'analytics')
    try {
      if (r.code === 0) analyticsCache = { at: Date.now(), value: JSON.parse(r.out) as Analytics }
    } catch {
      /* keep the last */
    }
    return analyticsCache.value
  })
  // One product, dug into by a chat with the analytics-dig skill, in the centre where the loop lives.
  orca.panels.handle('analytics.dig', async ({ product }) => {
    try {
      const cli = await centrePath(orca)
      const w = cli ? await holder(cli) : undefined
      if (!w) return { ok: false, error: 'no workspace holds the centre' }
      const prompt =
        `Load the analytics-dig skill and dig into ${product}: read _work/analytics-loop/latest.json and its open hypotheses ` +
        '(python harness/analytics-loop/loop.py list), say in five lines what moved, why, and the one change with the biggest lever, then wait.'
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: w.id,
        title: `Analytics: ${product}`,
        command: `claude ${q(prompt)}`
      })
      await tagTab(terminalId, 'Analytics')
      await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  orca.panels.handle('loop.run', async ({ id }) => {
    loops.at = 0
    return cli('automations', 'run', id)
  })
  orca.panels.handle('url.open', async ({ url }) => {
    if (!/^https:\/\//.test(url)) return { ok: false, error: 'https only' }
    return done(await run('open', [url]))
  })
  // The panel's ↻: forget every cache so the next reads go to Orca and the CLI again.
  orca.panels.handle('caches.reset', async () => {
    loops = { at: 0, list: [] }
    loopsCache = { at: 0, value: [] }
    analyticsCache = { at: 0, value: null }
    stats = { at: 0, value: null }
    inbox = null
    boxes = null
    mailroomCache = { at: 0, value: null }
    soloCache = { at: 0, value: null }
    return { ok: true }
  })
  // `solo` is the orchestrator: the one chat that reads every inbox, runs the loops and hands work out
  // (Rustam, 2026-12-12: the entry point for every process, ideally the only window). The panel keeps
  // it above the pins; with none open it offers to start one.
  let soloCache: { at: number; value: Session | null } = { at: 0, value: null }
  orca.panels.handle('solo.get', async () => {
    if (Date.now() - soloCache.at > 20_000) {
      const h = await here(orca, 'All')
      soloCache = { at: Date.now(), value: h.sessions.find((x) => /^solo$/i.test((x.title || '').trim())) ?? null }
    }
    // Its line is read every time: solo may have just said something.
    const r = await director(orca, 'say')
    let said: SoloSaid | null = null
    try {
      said = r.code === 0 ? ((JSON.parse(r.out) as SoloSaid).line ? (JSON.parse(r.out) as SoloSaid) : null) : null
    } catch {
      said = null
    }
    return { session: soloCache.value, said }
  })
  orca.panels.handle('panel.event', async (e) => {
    logEvent(e)
    return { ok: true }
  })
  orca.panels.handle('solo.start', async () => {
    try {
      const cli = await centrePath(orca)
      const w = cli ? await holder(cli) : undefined
      if (!w) return { ok: false, error: 'no workspace holds the director CLI' }
      const prompt =
        'You are solo, the orchestrator: the entry point for every process (CLAUDE.md, Orchestrator mode). Start with ' +
        '`solo standup`, the inboxes (/inbox-sweep) and the loops (`orca automations list --json`), then say in five lines ' +
        'what needs me today. Keep the threads moving; anything over a few tool calls goes to a subagent or an Orca ' +
        'worker (/orchestration), and you relay the result. End every report with `director say "<2-5 words>" --flag "<what needs me>"`: ' +
        'the Director panel shows that line next to you and each flag bright; only decisions that are mine go in a flag.'
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: w.id,
        title: 'solo',
        command: `claude -n solo ${q(prompt)}`
      })
      soloCache = { at: 0, value: null }
      await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  orca.panels.handle('board.cached', () => cached(orca))
  orca.panels.handle('board.refresh', () => refresh(orca))
  orca.panels.handle('here.get', ({ scope }) => here(orca, scope))
  orca.panels.handle('backlog.get', () => backlog(orca))
  // Two weeks of activity per view, for the strip of squares; read at most every ten minutes.
  let stats: { at: number; value: Stats | null } = { at: 0, value: null }
  orca.panels.handle('stats.get', async () => {
    if (stats.value && Date.now() - stats.at < 600_000) return stats.value
    const r = await director(orca, 'stats')
    try {
      if (r.code === 0) stats = { at: Date.now(), value: JSON.parse(r.out) as Stats }
    } catch {
      /* keep the last */
    }
    return stats.value
  })
  // Wiki pages and brain notes: a search, reading one in an editor tab, or a new chat about it. Both
  // happen in the workspace whose folder holds the file (the centre's own checkout).
  orca.panels.handle('notes.get', async ({ kind, query }) => {
    const r = await director(orca, 'notes', kind, ...query.split(/\s+/).filter(Boolean))
    let notes: Note[]
    try {
      if (r.code !== 0) return { notes: [], error: done(r).error ?? 'failed' }
      notes = JSON.parse(r.out) as Note[]
    } catch (e) {
      return { notes: [], error: message(e) }
    }
    // Colour by type (finding, decision, handoff; concept, guide, hub), from the same file as projects
    // (Rustam, 2026-12-12: type reads better than project here).
    const placed = notes.map((n) => ({ n, group: n.type || 'other', key: `type:${n.type || 'other'}` }))
    const nums = await colours(placed.map((p) => p.key))
    return { notes: placed.map(({ n, group, key }) => ({ ...n, group, colour: nums[key] })), error: null }
  })
  // Mail comes from solomail (solograph's local Gmail index, read-only here). The inbox view takes
  // ~5 s, so it is kept for five minutes; a search over the index answers in milliseconds.
  const SOLOGRAPH = `${homedir()}/.solo/bin/solograph`
  // The standalone solomail first: solograph bundles an older one, and 0.23.12 refused the whole
  // accounts.toml once it gained a Mailroom account (2026-12-13), which emptied the box buttons.
  const SOLOMAIL = `${homedir()}/.local/bin/solomail`
  const mailCli = (args: string[]) => (existsSync(SOLOMAIL) ? run(SOLOMAIL, args) : run(SOLOGRAPH, ['mail', ...args]))
  let inbox: { at: number; data: MailList } | null = null
  const mailRows = async (all: MailRow[]): Promise<MailRow[]> => {
    // Reminders repeat: the same sender and subject in one box is one row, newest first, with a count.
    const seen = new Map<string, MailRow>()
    for (const m of all) {
      const k = `${m.account}|${m.from}|${m.subject.replace(/^((re|fwd?|ynt|ilt):\s*)+/i, '')}`
      const had = seen.get(k)
      if (!had) seen.set(k, { ...m, count: 1 })
      else {
        had.count = (had.count ?? 1) + 1
        if (m.date > had.date) Object.assign(had, { ...m, count: had.count })
      }
    }
    const rows = [...seen.values()]
    const nums = await colours(rows.map((m) => `mail:${m.account}`))
    return rows.map((m) => ({ ...m, colour: nums[`mail:${m.account}`] }))
  }
  let boxes: string[] | null = null
  // Three ways in: what matters (solomail's ranked view), every new message in the inbox, or a search;
  // any of them narrowed to one box.
  orca.panels.handle('mail.get', async ({ query, box, all }) => {
    try {
      if (!boxes) {
        const s = await mailCli(['status', '--json'])
        boxes = s.code === 0 ? (JSON.parse(s.out) as { account: string }[]).map((a) => a.account) : []
      }
      const only = box ? ` account:${box}` : ''
      if (query.trim() || all) {
        const q = query.trim() ? query.trim() + only : `in:inbox newer_than:3d${only}`
        const r = await mailCli(['search', q, '--json', '-n', all && !query.trim() ? '300' : '60'])
        if (r.code !== 0) return { mail: [], groups: [], fresh: 0, boxes, error: r.err.trim() || 'mail search failed' }
        const rows = (JSON.parse(r.out) as MailRow[]).sort((x, y) => y.date.localeCompare(x.date))
        return { mail: await mailRows(rows), groups: [], fresh: rows.length, boxes, error: null }
      }
      if (!inbox || Date.now() - inbox.at > 300_000) {
        const r = await mailCli(['--json', '-n', '30'])
        if (r.code !== 0) return { mail: [], groups: [], fresh: 0, boxes, error: r.err.trim() || 'solomail failed' }
        const d = JSON.parse(r.out) as { new_in_inbox: number; important: MailRow[]; groups: MailGroup[] }
        inbox = { at: Date.now(), data: { mail: await mailRows(d.important), groups: d.groups, fresh: d.new_in_inbox, boxes, error: null } }
      }
      const d = inbox.data
      return box ? { ...d, mail: d.mail.filter((m) => m.account === box), groups: [], boxes } : { ...d, boxes }
    } catch (e) {
      return { mail: [], groups: [], fresh: 0, boxes: [], error: message(e) }
    }
  })
  // Mailroom: lists, sign-ups, sends and replies of the week, read live (a few seconds) and kept 5 minutes.
  let mailroomCache: { at: number; value: Mailroom | null } = { at: 0, value: null }
  orca.panels.handle('mailroom.get', async () => {
    if (mailroomCache.value && Date.now() - mailroomCache.at < 300_000) return mailroomCache.value
    const r = await director(orca, 'mailroom')
    try {
      if (r.code === 0) mailroomCache = { at: Date.now(), value: JSON.parse(r.out) as Mailroom }
    } catch {
      // keep the last good copy
    }
    return mailroomCache.value
  })
  // Closing a chat goes through `director close-chat`, the one rule every panel shares: the tab always
  // closes, the worktree only when nothing in it can be lost (Rustam, 2026-12-13).
  orca.panels.handle('chat.close', async ({ target, dry, allowIgnored }) => {
    const r = await director(orca, 'close-chat', target, ...(dry ? ['--dry'] : []), ...(allowIgnored ? ['--allow-ignored'] : []))
    try {
      return JSON.parse(r.out) as ChatClose
    } catch {
      return { ok: false, error: r.err.trim().split('\n').pop() || 'close-chat failed' }
    }
  })
  orca.panels.handle('mail.thread', async ({ id, account }) => {
    const r = await mailCli(['thread', id, '--account', account, '--json'])
    try {
      if (r.code !== 0) return { messages: [], error: r.err.trim() || 'no thread' }
      return { ...(JSON.parse(r.out) as { thread_id: string; messages: MailMessage[] }), error: null }
    } catch (e) {
      return { messages: [], error: message(e) }
    }
  })
  // A reply is a chat in 6-crm, where the money, client, visa and Teknokent skills live; the prompt reads
  // the thread and drafts the answer in his voice, as a Gmail draft, never sent. One chat per thread: a
  // second press goes back to it while its tab is open (Rustam, 2026-12-12).
  orca.panels.handle('mail.chat', async ({ id, account, subject }) => {
    try {
      const chats = ((await orca.storage.get('mail.chats')) as Record<string, string> | undefined) ?? {}
      // centrePath is the CLI file itself (…/harness/bin/director); 6-crm sits at the root of the workspace holding it.
      const cli = await centrePath(orca)
      const centreWs = cli ? await holder(cli) : undefined
      const crm = centreWs ? `${centreWs.path}/6-crm` : ''
      const w = crm ? await holder(crm) : undefined
      if (!w) return { ok: false, error: 'no workspace holds 6-crm' }
      const was = chats[id]
      if (was && [...(await liveTabs(orca, [w.id])).values()].some((x) => x.terminalId === was)) {
        await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
        await orca.host.call('terminal.focus', { terminalId: was })
        return { ok: true }
      }
      const rel = crm.slice(w.path.length + 1)
      const prompt =
        `Mail thread ${id} in the ${account} box ("${subject}"). Read it: ~/.solo/bin/solograph mail thread ${id} --account ${account}. ` +
        'Say in three lines who wants what and by when. Then draft my reply in the language of the thread, in my voice, through /solo:humanize; ' +
        "use this folder's skills when it is about invoices, clients, visas or Teknokent. Show me the draft; when I approve, save it as a Gmail draft " +
        `in that box with gws (gws-${account}); never send it.`
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: w.id,
        title: `Reply: ${subject}`.slice(0, 60),
        command: `${rel ? `cd ${rel} && ` : ''}claude ${q(prompt)}`
      })
      await tagTab(terminalId, 'Mail')
      await orca.storage.set('mail.chats', { ...chats, [id]: terminalId })
      await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  // Unsubscribe without a model when the sender offers RFC 8058 one-click; else a chat finds the way
  // (the body's link, the sender's settings page in Orca's browser) and does it. Either way the thread
  // leaves the inbox.
  orca.panels.handle('mail.unsubscribe', async ({ id, account, from, subject }) => {
    try {
      const email = /<([^>]+)>/.exec(from)?.[1] ?? from.trim()
      const dry = await mailCli(['unsubscribe', email])
      if (/one-click unsubscribe available/.test(dry.out + dry.err)) {
        const r = await mailCli(['unsubscribe', email, '--yes'])
        if (r.code !== 0) return { ok: false, error: r.err.trim() || 'unsubscribe failed' }
        await mailCli(['archive', `thread:${id} account:${account}`, '--yes'])
        inbox = null
        return { ok: true, how: 'one-click' as const }
      }
      const cli = await centrePath(orca)
      const w = cli ? await holder(cli) : undefined
      if (!w) return { ok: false, error: 'no workspace holds the centre' }
      const prompt =
        `Unsubscribe me from ${email} (box ${account}, thread ${id}, "${subject}"); it has no one-click header. ` +
        `Read the thread (~/.solo/bin/solograph mail thread ${id} --account ${account}), find the unsubscribe link or the ` +
        "sender's email settings, and do it in Orca's browser (/orca-cli). Never sign in, pay or send mail; if it needs a login, " +
        `tell me. Then archive it: ~/.solo/bin/solograph mail archive "thread:${id} account:${account}" --yes.`
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: w.id,
        title: `Unsubscribe: ${email}`.slice(0, 60),
        command: `claude ${q(prompt)}`
      })
      await tagTab(terminalId, 'Mail')
      await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true, how: 'chat' as const }
    } catch (e) {
      return fail(e)
    }
  })
  // Spam: everything from this sender in this box goes to Gmail's trash (30 days; `solomail undo`).
  orca.panels.handle('mail.spam', async ({ account, from }) => {
    const email = /<([^>]+)>/.exec(from)?.[1] ?? from.trim()
    const r = await mailCli(['trash', `from:${email} account:${account}`, '--yes'])
    if (r.code !== 0) return { ok: false, error: r.err.trim() || 'trash failed' }
    inbox = null
    return { ok: true }
  })
  // Archive takes the whole thread out of the inbox; `solomail undo` brings it back.
  orca.panels.handle('mail.archive', async ({ id, account }) => {
    const r = await mailCli(['archive', `thread:${id} account:${account}`, '--yes'])
    if (r.code !== 0) return { ok: false, error: r.err.trim() || 'archive failed' }
    inbox = null // the next look asks solomail again
    return { ok: true }
  })
  // Gmail in the browser, signed in as the box the message came from (iCloud has no web link by id).
  orca.panels.handle('mail.web', async ({ id, account }) => {
    const r = await mailCli(['status', '--json'])
    try {
      const box = (JSON.parse(r.out) as { account: string; imap: string | null; index: { email: string } }[]).find(
        (a) => a.account === account
      )
      if (!box || box.imap) return { ok: false, error: `no web link for ${account}` }
      await run('open', [`https://mail.google.com/mail/u/${box.index.email}/#all/${id}`])
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  const holder = async (path: string) => {
    const { workspaces } = await orca.host.call('workspace.list', {})
    return workspaces.filter((w) => under(path, w.path)).sort((a, b) => b.path.length - a.path.length)[0]
  }
  const readNote = async (path: string): Promise<Done> => {
    try {
      const w = await holder(path)
      if (!w) return { ok: false, error: 'no workspace holds this file' }
      const rel = path.slice(w.path.length + 1) // editor.open wants it relative to the workspace
      // Read it where you are when your workspace has the same file (a worktree of that project);
      // else go to the workspace that holds it, or the editor tab opens out of sight.
      const ctx = await orca.host.call('workspace.readContext')
      const { workspaces } = await orca.host.call('workspace.list', {})
      const mine = workspaces.find((x) => x.id === ctx?.workspaceId)
      if (mine && mine.id !== w.id && (await run('test', ['-f', `${mine.path}/${rel}`])).code === 0) {
        await orca.host.call('editor.open', { workspaceId: mine.id, path: rel })
        return { ok: true }
      }
      if (mine?.id !== w.id) await orca.host.call('workspace.open', { workspaceId: w.id })
      await orca.host.call('editor.open', { workspaceId: w.id, path: rel })
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  }
  orca.panels.handle('note.read', ({ path }) => readNote(path))
  // The reader's [[link]]: a wiki page by name, in the centre's wiki/ (names are unique there).
  orca.panels.handle('wiki.open', async ({ name }) => {
    const cli = await centrePath(orca)
    const w = cli ? await holder(cli) : undefined
    if (!w) return { ok: false, error: 'no workspace holds the centre' }
    const path = `${w.path}/wiki/${name}.md`
    if ((await run('test', ['-f', path])).code !== 0) return { ok: false, error: `no page ${name}` }
    return readNote(path)
  })
  orca.panels.handle('note.links', async ({ path }) => {
    const r = await director(orca, 'links', path)
    try {
      return r.code === 0 ? (JSON.parse(r.out) as Links) : { out: [], back: [] }
    } catch {
      return { out: [], back: [] }
    }
  })
  // A new page: from the template (`director new-note`, titled with what is in the search box), opened
  // for writing; or a chat in the centre's workspace with the skill that writes one.
  orca.panels.handle('note.new', async ({ kind, title }) => {
    const r = await director(orca, 'new-note', kind, ...title.split(/\s+/).filter(Boolean))
    try {
      const got = JSON.parse(r.out) as { ok: boolean; path?: string; error?: string }
      return got.ok && got.path ? await readNote(got.path) : { ok: false, error: got.error ?? 'failed' }
    } catch {
      return done(r)
    }
  })
  orca.panels.handle('note.skill', async ({ kind, title }) => {
    try {
      const cli = await centrePath(orca)
      const w = cli ? await holder(cli) : undefined
      if (!w) return { ok: false, error: 'no workspace holds the centre' }
      const about = title ? ` about: ${title}` : ''
      const prompt =
        kind === 'wiki' ? `/wiki-note${about}` : `Capture a note to the brain with solograph capture${about}. Take what I tell you next.`
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: w.id,
        title: kind === 'wiki' ? 'New wiki page' : 'New brain note',
        command: `claude ${q(prompt)}`
      })
      await tagTab(terminalId, kind === 'wiki' ? 'Wiki' : 'Brain')
      await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  orca.panels.handle('note.chat', async ({ path, title }) => {
    try {
      const w = await holder(path)
      if (!w) return { ok: false, error: 'no workspace holds this file' }
      const rel = path.slice(w.path.length + 1)
      const prompt = `We are working on ${rel} ("${title}"). Read it, and for a wiki page the rules in .claude/rules/wiki-blog.md; then say in three lines what it holds and wait for what I want changed.`
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const { terminalId } = await orca.host.call('terminal.create', { workspaceId: w.id, title, command: `claude ${q(prompt)}` })
      await tagTab(terminalId, path.includes('/wiki/') ? 'Wiki' : 'Brain')
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  orca.panels.handle('backlog.close', async ({ id, how }) => {
    const r = await director(orca, 'close', id, how)
    try {
      return r.code === 0 ? (JSON.parse(r.out) as Done) : done(r)
    } catch {
      return done(r)
    }
  })
  // A topic with no open chat starts one: a worktree of its project with a Claude agent briefed on
  // it, linked to the topic so the panel and `director here` know why the tab exists.
  orca.panels.handle('backlog.start', async ({ id, root }) => {
    const prompt = `Work on registry topic ${id}. Read it first: \`solo task show ${id}\`. Do its next open item; when done, record it with \`solo task\` (done, next, note).`
    const r = await run('orca', [
      'worktree',
      'create',
      '--name',
      id,
      '--repo',
      `path:${root}`,
      '--no-parent',
      '--agent',
      'claude',
      '--prompt',
      prompt,
      '--activate',
      '--json'
    ])
    if (r.code !== 0) return done(r)
    const path = /"path"\s*:\s*"([^"]+)"/.exec(r.out)?.[1]
    if (path) await director(orca, 'link', path, id)
    return { ok: true }
  })

  // The chat where this plugin is built (Rustam, 2026-12-12): its worktree's live chat; else its last
  // chat there, resumed; else a new worktree with a brief. The worktree's name is a setting.
  orca.panels.handle('session.open', async ({ sessionId, agent, workspaceId, terminalId }) => {
    logEvent({ kind: 'open', solo: sessionId === soloCache.value?.sessionId })
    try {
      // A tab that runs the session already: go there. Only a closed one is resumed in a new tab.
      // A pin remembers where the chat was; a resumed chat may live in another workspace's tab now.
      const everywhere = async () =>
        (
          await liveTabs(
            orca,
            (await orca.host.call('workspace.list')).workspaces.map((w) => w.id)
          )
        ).get(sessionId)
      const tab = terminalId ?? (await liveTabs(orca, [workspaceId])).get(sessionId)?.terminalId ?? (await everywhere())?.terminalId
      if (tab) {
        await orca.host.call('terminal.focus', { terminalId: tab })
        return { ok: true }
      }
      const r = await orca.host.call('agent.resume', { workspaceId, agent: agent as never, sessionId })
      await orca.host.call('terminal.focus', { terminalId: r.terminalId })
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })
  orca.panels.handle('dev.open', async () => {
    try {
      const set = await orca.settings.get('devWorktree')
      const name = typeof set === 'string' && set.trim() ? set.trim() : 'director-panel'
      const { workspaces } = await orca.host.call('workspace.list', {})
      const w = workspaces.find((x) => x.path.split('/').pop() === name)
      if (w) {
        await orca.host.call('workspace.open', { workspaceId: w.id }).catch(() => undefined)
        const live = await liveTabs(orca, [w.id])
        const tab = [...live.values()][0]
        if (tab) {
          await orca.host.call('terminal.focus', { terminalId: tab.terminalId })
          return { ok: true }
        }
      }
      // No open chat: always a new one, in the plugin's own folder, where its CLAUDE.md gives the context.
      for (const x of workspaces) {
        if ((await run('test', ['-f', `${x.path}/orca-plugins/director/CLAUDE.md`])).code !== 0) continue
        const prompt = 'Read CLAUDE.md and README.md here, say in three lines where the plugin stands, then wait for what I want changed.'
        const q = (s: string): string => `'${s.replace(/'/g, `'\\''`)}'`
        const { terminalId } = await orca.host.call('terminal.create', {
          workspaceId: x.id,
          title: 'Director plugin',
          command: `cd orca-plugins/director && claude ${q(prompt)}`
        })
        await orca.host.call('workspace.open', { workspaceId: x.id }).catch(() => undefined)
        await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
        return { ok: true }
      }
      return { ok: false, error: 'no workspace holds orca-plugins/director' }
    } catch (e) {
      return fail(e)
    }
  })

  orca.panels.handle('runs.collect', async ({ automationId }) => {
    const r = await director(orca, 'collect', automationId)
    if (r.code !== 0) return done(r)
    const res = JSON.parse(r.out) as { closed: number; note: string | null }
    void refresh(orca)
    return { ok: true, ...res }
  })

  orca.panels.handle('runs.show', ({ handle }) => cli('terminal', 'switch', '--terminal', handle))
  orca.panels.handle('automation.run', ({ id }) => cli('automations', 'run', id))

  orca.panels.handle('clipboard.copy', async ({ text }) => {
    const r = await run('pbcopy', [], text)
    return { ok: r.code === 0 }
  })

  // `director show <topic>` in a new tab of the focused workspace: the CLI knows how to print a topic.
  orca.panels.handle('topic.open', async ({ topic }) => {
    try {
      const ctx = await orca.host.call('workspace.readContext')
      if (!ctx?.workspaceId) return { ok: false, error: 'no focused workspace' }
      const q = (x: string): string => `'${x.replace(/'/g, `'\\''`)}'`
      const command = `${q(await directorPath(orca))} show ${q(topic)}`
      const { terminalId } = await orca.host.call('terminal.create', {
        workspaceId: ctx.workspaceId,
        title: topic,
        command
      })
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })

  orca.commands.register('director.sendMorningBoard', async () => {
    const r = await director(orca, '--send')
    return r.code === 0 ? 'Director: morning board sent' : `Director: send failed (${done(r).error})`
  })
}
