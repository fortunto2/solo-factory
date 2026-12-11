// Runs harness/bin/director (the single source of every number and every action on the board) and
// asks Orca for what only Orca knows: the focused workspace, its sessions, and their tabs.
import { execFile } from 'node:child_process'
import { homedir } from 'node:os'
import type { OrcaWorkerApi } from 'orca/worker'
import type { Board, Done, Here, Scope, Session, Snapshot } from './protocol'

const KEY = 'board'

function run(file: string, args: string[], input?: string): Promise<{ out: string; err: string; code: number }> {
  return new Promise((resolve) => {
    const child = execFile(file, args, { timeout: 110_000, maxBuffer: 8 << 20 }, (error, out, err) =>
      resolve({ out: String(out), err: String(err), code: error ? Number(error.code) || 1 : 0 })
    )
    if (input !== undefined) child.stdin?.end(input)
  })
}

async function director(orca: OrcaWorkerApi, ...args: string[]): Promise<{ out: string; err: string; code: number }> {
  const set = await orca.settings.get('director')
  const p = typeof set === 'string' && set.trim() ? set.trim() : 'director'
  return run(p.startsWith('~/') ? homedir() + p.slice(1) : p, args) // an executable: a script with a shebang, or a name on PATH
}

const fail = (e: unknown): Done => ({ ok: false, error: e instanceof Error ? e.message : String(e) })
const lastLine = (s: string): string => s.trim().split('\n').pop() || ''

async function cached(orca: OrcaWorkerApi): Promise<Snapshot> {
  const v = (await orca.storage.get(KEY)) as Snapshot | null
  return v ?? { board: null, at: null, error: null }
}

async function refresh(orca: OrcaWorkerApi): Promise<Snapshot> {
  const r = await director(orca, '--json')
  const prev = await cached(orca)
  let snap: Snapshot
  try {
    if (r.code !== 0) throw new Error(lastLine(r.err) || `exit ${r.code}`)
    snap = { board: JSON.parse(r.out) as Board, at: Date.now(), error: null }
  } catch (e) {
    snap = { ...prev, error: e instanceof Error ? e.message : String(e) } // keep the last good board
  }
  await orca.storage.set(KEY, snap)
  orca.panels.post('board.changed', snap)
  return snap
}

async function here(orca: OrcaWorkerApi, scope: Scope): Promise<Here> {
  const empty: Here = { workspaceId: null, path: null, worktree: null, parent: null, topic: null, topics: [], sessions: [] }
  const ctx = await orca.host.call('workspace.readContext')
  if (!ctx?.workspaceId) return empty
  const { workspaces } = await orca.host.call('workspace.list')
  const byId = new Map(workspaces.map((w) => [w.id, w]))
  const ws = byId.get(ctx.workspaceId)
  const agents = await orca.host.call('agents.list', { workspaceId: ctx.workspaceId }).catch(() => ({ agents: [] }))
  const ids = agents.agents.map((a) => a.sessionId).filter((x): x is string => !!x)
  const r = ws ? await director(orca, 'here', ws.path, '--sessions', ids.join(',')) : null
  const info = r && r.code === 0 ? JSON.parse(r.out) : {}
  const sessions = markRuns(await listSessions(orca, scope, ctx.workspaceId, ws?.projectId ?? null, byId), (await cached(orca)).board, byId)
  return {
    ...empty,
    ...info,
    workspaceId: ctx.workspaceId,
    path: ws?.path ?? null,
    worktree: info.worktree ?? ctx.displayName,
    sessions,
    ...(r && r.code !== 0 ? { error: lastLine(r.err) } : {})
  }
}

type Ws = { id: string; name: string; projectId?: string | null; branch: string | null }

/** A session title is often the start of its first message: drop tags and ids, keep words. */
function cleanTitle(t: string): string {
  const s = t.replace(/<[^>]*>/g, ' ').replace(/^[#\s]+/, '').replace(/\s+/g, ' ').trim()
  return /^claude [0-9a-f]{8}$/i.test(s) || !s ? '' : s
}

/** Sessions of one workspace, of every workspace of its project, or of all: newest first, at most
 *  4 per workspace (3 for All), so each workspace is one short group. */
async function listSessions(
  orca: OrcaWorkerApi,
  scope: Scope,
  workspaceId: string,
  projectId: string | null,
  byId: Map<string, Ws>
): Promise<Session[]> {
  const call = (p: { workspaceId?: string; limit: number }) =>
    orca.host.call('agent.listSessions', p).then((r) => r.sessions).catch(() => [])
  let rows
  if (scope === 'Workspace') rows = await call({ workspaceId, limit: 12 })
  else if (scope === 'Project') {
    const ids = [...byId.values()].filter((w) => projectId && w.projectId === projectId).map((w) => w.id)
    rows = (await Promise.all(ids.map((id) => call({ workspaceId: id, limit: 4 })))).flat()
  } else rows = await call({ limit: 200 })
  const per = new Map<string, number>()
  const cap = scope === 'Workspace' ? 12 : scope === 'Project' ? 4 : 3
  const since = scope === 'Workspace' ? 0 : Date.now() - 14 * 86_400_000 // older sessions only in their own workspace
  return rows
    .filter((s) => s.updatedAt >= since)
    .sort((x, y) => y.updatedAt - x.updatedAt)
    .filter((s) => {
      const k = s.workspaceId ?? ''
      per.set(k, (per.get(k) ?? 0) + 1)
      return (per.get(k) ?? 0) <= cap
    })
    .slice(0, 24)
    .map((s) => ({
      sessionId: s.sessionId,
      agent: s.agent,
      title: cleanTitle(s.title) || `${s.agent} session`,
      workspaceId: s.workspaceId,
      where: (s.workspaceId && byId.get(s.workspaceId)?.name) || s.branch || '',
      updatedAt: s.updatedAt,
      createdAt: s.createdAt ?? undefined,
      running: s.running
    }))
}

/** Marks sessions an automation run started: same worktree path (runs name it `<repo>::<path>`,
 *  sessions by Orca identity), created within 3 minutes of the run's start. */
function markRuns(list: Session[], board: Board | null, byId: Map<string, Ws & { path?: string }>): Session[] {
  const starts = board?.run_starts ?? []
  return list.map((s) => {
    const path = s.workspaceId ? byId.get(s.workspaceId)?.path : undefined
    const hit = starts.find(
      (r) => !!path && r.workspace?.split('::').pop() === path && Math.abs((s.createdAt ?? 0) - r.at) < 180_000
    )
    return hit ? { ...s, automation: hit.automation } : s
  })
}

async function cli(...args: string[]): Promise<Done> {
  const r = await run('orca', [...args, '--json'])
  return r.code === 0 ? { ok: true } : { ok: false, error: lastLine(r.err) || lastLine(r.out) }
}

export default function activate(orca: OrcaWorkerApi): void {
  orca.panels.handle('board.cached', () => cached(orca))
  orca.panels.handle('board.refresh', () => refresh(orca))
  orca.panels.handle('here.get', ({ scope }) => here(orca, scope))

  orca.panels.handle('session.open', async ({ sessionId, agent, workspaceId }) => {
    try {
      // A tab that runs the session already: go there. Only a closed one is resumed in a new tab.
      const live = await orca.host.call('agents.list', { workspaceId }).catch(() => ({ agents: [] }))
      const tab = live.agents.find((a) => a.sessionId === sessionId && a.terminalId)
      if (tab?.terminalId) {
        await orca.host.call('terminal.focus', { terminalId: tab.terminalId })
        return { ok: true }
      }
      const r = await orca.host.call('agent.resume', { workspaceId, agent: agent as never, sessionId })
      await orca.host.call('terminal.focus', { terminalId: r.terminalId })
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })

  orca.panels.handle('topic.link', async ({ path, topic }) => {
    const r = await director(orca, 'link', path, topic)
    return r.code === 0 ? { ok: true } : { ok: false, error: lastLine(r.err) }
  })

  orca.panels.handle('runs.collect', async ({ automationId }) => {
    const r = await director(orca, 'collect', automationId)
    if (r.code !== 0) return { ok: false, error: lastLine(r.err) }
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

  orca.panels.handle('terminal.run', async ({ command, title }) => {
    try {
      const ctx = await orca.host.call('workspace.readContext')
      if (!ctx?.workspaceId) return { ok: false, error: 'no focused workspace' }
      const { terminalId } = await orca.host.call('terminal.create', { workspaceId: ctx.workspaceId, title, command })
      await orca.host.call('terminal.focus', { terminalId }).catch(() => undefined)
      return { ok: true }
    } catch (e) {
      return fail(e)
    }
  })

  orca.commands.register('director.sendMorningBoard', async () => {
    const r = await director(orca, '--send')
    return r.code === 0 ? 'Director: morning board sent' : `Director: send failed (${lastLine(r.err)})`
  })
}
