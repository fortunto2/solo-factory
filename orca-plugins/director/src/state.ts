// Panel state and the actions behind its buttons. Every action is a worker request; the worker runs
// director or asks Orca. Atoms keyed by name survive a reload; pins live in the plugin's storage.
import { atom, plugin, read, set, update } from 'orca'
import type { Decision, Here, Pin, Scope, Session, Snapshot } from './protocol'

export const snap = atom<Snapshot>({ board: null, at: null, error: null })
export const here = atom<Here | null>('here', null, { persist: 'plugin' })
export const loading = atom(false)
/** The workspace Here is switching to, while what it shows still belongs to the previous one. */
export const going = atom<string | null>(null)
export const flash = atom<string | null>(null)
export const view = atom('view', 'Here', { persist: 'plugin' })
export const scope = atom<Scope>('scope', 'Project', { persist: 'plugin' })
export const openRow = atom<string | null>(null)
export const openRuns = atom<string | null>(null)
export const pins = atom<Pin[]>('pins', [], { persist: 'storage' })

export function say(text: string): void {
  set(flash, text)
  setTimeout(() => set(flash, null), 3000)
}

const err = (e: unknown): string => (e instanceof Error ? e.message : String(e))

/** The new board arrives as the worker's board.changed event, the one way snap is set from it. */
export async function refresh(): Promise<void> {
  set(loading, true)
  try {
    await plugin.request('board.refresh', undefined, { timeoutMs: 120_000 })
  } catch (e) {
    set(snap, { ...read(snap), error: err(e) })
  } finally {
    set(loading, false)
  }
}

/** The last answer per workspace and scope: a switch shows it at once, the fresh one replaces it. */
const seen = new Map<string, Here>()
const key = (workspaceId: string | null | undefined) => `${workspaceId}|${read(scope)}`

/** Shows what this workspace looked like last time, if it was seen; false when it never was. */
export function fromCache(workspaceId: string | null | undefined): boolean {
  const h = seen.get(key(workspaceId))
  if (h) set(here, h)
  return !!h
}

let inFlight: Promise<void> | null = null
let again = false

/** One here.get at a time; calls made meanwhile collapse into a single rerun after it. */
export async function loadHere(): Promise<void> {
  if (inFlight) {
    again = true
    return inFlight
  }
  inFlight = (async () => {
    do {
      again = false
      try {
        const h = await plugin.request('here.get', { scope: read(scope) }, { timeoutMs: 60_000 })
        seen.set(key(h.workspaceId), h)
        set(here, h)
      } catch (e) {
        say(`Here: ${err(e)}`)
      }
    } while (again)
  })()
  try {
    await inFlight
  } finally {
    inFlight = null
    set(going, null)
  }
}

export function reloadAll(): void {
  void refresh()
  void loadHere()
}

export async function setScope(s: Scope): Promise<void> {
  set(scope, s)
  fromCache(read(here)?.workspaceId)
  await loadHere()
}

async function act(p: Promise<{ ok: boolean; error?: string }>, done?: string): Promise<boolean> {
  try {
    const r = await p
    if (!r.ok) say(r.error || 'failed')
    else if (done) say(done)
    return r.ok
  } catch (e) {
    say(err(e))
    return false
  }
}

export function openSession(s: Pick<Session, 'sessionId' | 'agent' | 'workspaceId' | 'terminalId'>): void {
  if (!s.workspaceId) return say('session has no workspace')
  // A pin knows no tab: take it from the list on screen, or the worker searches every workspace (slow).
  const terminalId = s.terminalId ?? read(here)?.sessions.find((x) => x.sessionId === s.sessionId)?.terminalId
  void act(
    plugin.request('session.open', {
      sessionId: s.sessionId,
      agent: s.agent,
      workspaceId: s.workspaceId,
      ...(terminalId ? { terminalId } : {})
    })
  )
}

export function pin(s: Session): void {
  if (!s.workspaceId) return
  update(pins, (p) =>
    p.some((x) => x.sessionId === s.sessionId)
      ? p
      : [
          ...p,
          {
            sessionId: s.sessionId,
            agent: s.agent,
            title: s.title,
            workspaceId: s.workspaceId!,
            where: s.where
          }
        ]
  )
}

export function unpin(id: string): void {
  update(pins, (p) => p.filter((x) => x.sessionId !== id))
}

export function copy(d: Decision): void {
  void act(plugin.request('clipboard.copy', { text: d.cmd }), `Copied: ${d.cmd}`)
}

export function openTopic(topic: string): void {
  void act(plugin.request('topic.open', { topic }))
}

export async function collect(automationId: string, name: string): Promise<void> {
  try {
    const r = await plugin.request('runs.collect', { automationId }, { timeoutMs: 120_000 })
    say(r.ok ? `${name}: closed ${r.closed ?? 0}${r.note ? `, reports in ${r.note}` : ''}` : r.error || 'failed')
  } catch (e) {
    say(err(e))
  }
}

export function showTab(handle: string): void {
  void act(plugin.request('runs.show', { handle }))
}

export function runAutomation(id: string, name: string): void {
  void act(plugin.request('automation.run', { id }), `${name}: started`)
}
