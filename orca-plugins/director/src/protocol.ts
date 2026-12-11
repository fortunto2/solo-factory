// The panel <-> worker contract. The board's shape is harness/bin/director --json; this file only
// types it, the numbers are computed there.
export {}

declare module 'orca' {
  interface PluginRequests {
    'board.cached': { output: Snapshot }
    'board.refresh': { output: Snapshot }
    /** The focused workspace: the topic behind it and the sessions in the chosen scope. */
    'here.get': { input: { scope: Scope }; output: Here }
    /** Shows a session's tab, resuming it when its tab was closed. */
    'session.open': { input: { sessionId: string; agent: string; workspaceId: string }; output: Done }
    'topic.link': { input: { path: string; topic: string }; output: Done }
    'runs.collect': { input: { automationId: string }; output: Done & { closed?: number; note?: string | null } }
    'runs.show': { input: { handle: string }; output: Done }
    'automation.run': { input: { id: string }; output: Done }
    'clipboard.copy': { input: { text: string }; output: Done }
    'terminal.run': { input: { command: string; title: string }; output: Done }
  }
  interface PluginPanelEvents {
    'board.changed': Snapshot
  }
}

export type Done = { ok: boolean; error?: string }
export type Scope = 'Workspace' | 'Project' | 'All'
export type Snapshot = { board: Board | null; at: number | null; error: string | null }

export type Metric = { key: string; baseline: number; last: number | null; good: 'up' | 'down' }
export type Loop = {
  loop: string
  trust: string
  attempts_24h: number
  improved: number
  reverted: number
  items: string[]
  metric: Metric | null
}
export type Decision = {
  late: number
  ref: string
  source: string
  what: string
  why: string | null
  due: string | null
  since: string | null
  age: number
  default: string | null
  expires: string | null
  topic: string | null
  cmd: string
}
export type BrainNote = { kind: string; title: string; path: string; date: string }
export type Bet = {
  id: string
  product: string
  claim: string
  metric: string
  good: 'up' | 'down'
  deadline: string
  overdue: boolean
  baseline: number
  current: number | null
}
export type Automation = {
  id: string
  name: string
  last_run: number | null
  status: string
  precheck_exit: number | null
  period_s: number
  red: boolean
  why: string
}
export type RunTab = { handle: string; run: number; status: string; started: number | null; title: string }
export type RunGroup = {
  automation_id: string
  name: string
  tabs: RunTab[]
  done: number
  failed: number
  working: number
  closable: number
}
export type Board = {
  at: string
  loops: Loop[]
  decisions: Decision[]
  asks_total: number
  asks_made: string | null
  hidden: number
  expired: number
  brain?: BrainNote[]
  bets?: Bet[]
  automations?: Automation[]
  runs?: RunGroup[]
  run_starts?: { automation: string; workspace: string | null; at: number }[]
}

export type TopicRef = { id: string; title: string }
export type Topic = TopicRef & { why: string; ball: string | null; next: string; links: TopicRef[] }
export type Session = {
  sessionId: string
  agent: string
  title: string
  workspaceId: string | null
  where: string
  updatedAt: number
  createdAt?: number
  running: boolean
  /** Set when the session was started by an automation run. */
  automation?: string
}
export type Here = {
  workspaceId: string | null
  path: string | null
  worktree: string | null
  parent: string | null
  topic: Topic | null
  topics: TopicRef[]
  sessions: Session[]
  error?: string
}
export type Pin = { sessionId: string; agent: string; title: string; workspaceId: string; where: string }
