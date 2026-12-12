// Panel state and the actions behind its buttons. Every action is a worker request; the worker runs
// director or asks Orca. Atoms keyed by name survive a reload.
import { atom, plugin, read, set } from 'orca'
import type { Decision, Snapshot } from './protocol'

export const snap = atom<Snapshot>({ board: null, at: null, error: null })
export const loading = atom(false)
export const flash = atom<string | null>(null)
export const view = atom('view', 'Decide', {
  persist: 'plugin',
  version: 2,
  migrate: (v) => (v === 'Here' || typeof v !== 'string' ? 'Decide' : v)
}) // v1 could hold 'Here'
export const openRow = atom<string | null>(null)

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

export function reloadAll(): void {
  void refresh()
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
