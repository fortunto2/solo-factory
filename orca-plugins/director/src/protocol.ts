// The panel <-> worker contract. The board's shape is `director --json`; this file types only the
// fields the panel reads, the numbers are computed there.
export {}

declare module 'orca' {
  interface PluginRequests {
    'board.cached': { output: Snapshot }
    'board.refresh': { output: Snapshot }
    /** The focused workspace: the topic behind it and the sessions in the chosen scope. */
    'here.get': { input: { scope: Scope }; output: Here }
    'backlog.get': { input: void; output: Backlog }
    'backlog.start': { input: { id: string; root: string }; output: Done }
    'dev.open': { input: void; output: Done }
    'stats.get': { input: void; output: Stats | null }
    'notes.get': { input: { kind: 'wiki' | 'brain'; query: string }; output: { notes: Note[]; error: string | null } }
    'note.read': { input: { path: string }; output: Done }
    'section.get': { input: { section: string }; output: { loops: ViewLoop[]; chats: Session[]; error: string | null } }
    'analytics.get': { input: void; output: Analytics | null }
    'analytics.dig': { input: { product: string }; output: Done }
    'loops.get': { input: void; output: ViewLoop[] }
    'loop.run': { input: { id: string }; output: Done }
    'url.open': { input: { url: string }; output: Done }
    'mail.get': { input: { query: string; box: string; all: boolean }; output: MailList }
    'mailroom.get': { input: void; output: Mailroom | null }
    'chat.close': { input: { target: string; dry: boolean; allowIgnored?: boolean }; output: ChatClose }
    'mail.thread': { input: { id: string; account: string }; output: { thread_id?: string; messages: MailMessage[]; error: string | null } }
    'mail.chat': { input: { id: string; account: string; subject: string }; output: Done }
    'mail.archive': { input: { id: string; account: string }; output: Done }
    'mail.unsubscribe': {
      input: { id: string; account: string; from: string; subject: string }
      output: { ok: boolean; error?: string; how?: 'one-click' | 'chat' }
    }
    'mail.spam': { input: { account: string; from: string }; output: Done }
    'mail.web': { input: { id: string; account: string }; output: Done }
    'wiki.open': { input: { name: string }; output: Done }
    'note.links': { input: { path: string }; output: Links }
    'note.new': { input: { kind: 'wiki' | 'brain'; title: string }; output: Done }
    'note.skill': { input: { kind: 'wiki' | 'brain'; title: string }; output: Done }
    'note.chat': { input: { path: string; title: string }; output: Done }
    'backlog.close': { input: { id: string; how: 'done' | 'drop' }; output: Done }
    /** Shows a session's tab, resuming it when its tab was closed. */
    'caches.reset': { input: void; output: Done }
    'solo.get': { input: void; output: { session: Session | null; said: SoloSaid | null } }
    'panel.event': { input: { kind: string; view?: string; flag?: string }; output: Done }
    'solo.start': { input: void; output: Done }
    'session.open': {
      input: {
        sessionId: string
        agent: string
        workspaceId: string
        terminalId?: string
      }
      output: Done
    }
    'runs.collect': {
      input: { automationId: string }
      output: Done & { closed?: number; note?: string | null }
    }
    'runs.show': { input: { handle: string }; output: Done }
    'automation.run': { input: { id: string }; output: Done }
    'clipboard.copy': { input: { text: string }; output: Done }
    /** Runs `director show <topic>` in a new tab of the focused workspace. */
    'topic.open': { input: { topic: string }; output: Done }
  }
  interface PluginPanelEvents {
    'board.changed': Snapshot
  }
}

export type Done = { ok: boolean; error?: string }
export type Scope = 'Workspace' | 'Project' | 'All'
export type Snapshot = {
  board: Board | null
  at: number | null
  error: string | null
}

export type Metric = {
  key: string
  baseline: number
  last: number | null
  good: 'up' | 'down'
}
export type Loop = {
  loop: string
  trust: string
  attempts_24h: number
  improved: number
  reverted: number
  metric: Metric | null
}
export type Decision = {
  late: number
  ref: string
  what: string
  due: string | null
  age: number
  /** What happens if you do nothing, as a sentence. */
  fallback: string
  topic: string | null
  cmd: string
}
export type BrainNote = { kind: string; title: string; path: string }
export type Bet = {
  id: string
  product: string
  claim: string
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
  red: boolean
  why: string
}
export type RunTab = { handle: string; run: number }
export type RunGroup = {
  automation_id: string
  name: string
  tabs: RunTab[]
  done: number
  failed: number
  working: number
  closable: number
}
/** One number on the metrics bar: what it is now, its start if it has one, and which way is good.
 *  `tone` is the CLI's verdict when it has one; the panel only paints it. */
export type Gauge = {
  key: string
  label: string
  value: number | string | null
  baseline?: number | null
  good?: 'up' | 'down'
  tone?: 'ok' | 'warn' | 'bad'
  /** What the number counts, for the tooltip. */
  note?: string
}
/** One scheduled job of an always-on agent (a machine that runs agent jobs on a schedule): its last
 *  run and what state it is in now. Anything but `ok` is something it is not doing today. */
export type AgentJob = {
  id: string
  title: string
  area?: string
  /** The schedule in words, e.g. "weekdays 15:30". */
  when: string
  last_run: number | null
  status: 'ok' | 'red' | 'late' | 'held' | 'never'
  why: string
}
/** An always-on agent, from the files it syncs: its jobs, its open proposals, its limit readings. */
export type AlwaysOn = {
  name: string
  /** When its state was last synced here (ms). */
  synced_at: number | null
  /** Its own last status line. */
  note?: string
  proposals: { title: string }[]
  limits?: { side: string; at?: string | null; five_hour?: number; seven_day?: number }[]
  jobs: AgentJob[]
}
/** The board. Every section but the decisions is optional: a section the CLI does not print is not
 *  drawn, so one panel serves directors with different sources. */
export type Board = {
  at: string
  loops?: Loop[]
  decisions: Decision[]
  asks_total: number
  brain?: BrainNote[]
  bets?: Bet[]
  automations?: Automation[]
  runs?: RunGroup[]
  /** A session created in `path` between `from` and `to` (ms) belongs to that automation's run. */
  run_starts?: {
    automation: string
    path: string | null
    from: number
    to: number
  }[]
  /** The metrics bar on top of the panel. */
  metrics?: Gauge[]
  /** An always-on agent's tab. */
  box?: AlwaysOn
  /** The Sessions panel views this director can feed; absent = all of them. */
  views?: string[]
  totals: { kept?: number; back?: number; red?: number; run_tabs?: number }
  windows: { loops?: string; bets?: string; brain?: string }
}

export type TopicRef = { id: string; title: string }
export type Topic = TopicRef & {
  why: string
  ball: string | null
  next: string
  links: TopicRef[]
}
export type Session = {
  sessionId: string
  agent: string
  title: string
  workspaceId: string | null
  /** The open tab that runs it, if any, and what the agent there is doing. */
  terminalId?: string
  state?: 'working' | 'blocked' | 'waiting' | 'done'
  where: string
  /** The workspace's folder from the home folder, for a hint. */
  folder?: string
  /** Its project's own checkout, from the home folder: the project a worktree belongs to. */
  root?: string
  /** Its project's colour number, the same in the panel and the status line: hue = n * 137.508 + 20. */
  colour?: number
  /** How heavy the chat is now, from `director weight`: score 1-10 = mean of context and pace. */
  weight?: Weight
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
  /** The focused workspace's folder name, as a group's `where`: "project · worktree" or "outer/inner". */
  where: string | null
  parent: string | null
  /** Workspaces whose folders hold the focused one; their sessions are listed too. */
  above: string[]
  /** The project holding the director CLI: the centre, listed first. */
  home: string | null
  /** The focused project's colour number (see colour below). */
  colour?: number
  topic: Topic | null
  topics: TopicRef[]
  sessions: Session[]
  /** The board's `views`: the Sessions panel shows only these when set. */
  views?: string[]
  error?: string
}

/** A chat's load: score 1-10, its context in tokens, output tokens in the last ten minutes (its own
 *  and its subagents'), and how many subagents wrote in that window. */
export type Weight = {
  score: number
  own: number
  ctx: number
  out10m: number
  agents: number
  /** The session's /goal, read from Claude Code's goal_status lines in the transcript's tail. */
  goal?: { condition: string; met: boolean; since: string | null; durationMs: number | null }
}

/** One open topic of the registry, as `director backlog` prints it. */
export type RawTopic = {
  id: string
  title: string
  proj: string
  status: string
  /** The ball is on the owner by name: his move. */
  yours: boolean
  next: string
  open: number
  items: number
  due: string | null
  updated: string | null
  sessions: string[]
  /** Whose move, as the registry names it. */
  ball: string
  why: string
  /** Open items, the first six. */
  todo: { n: number; title: string; next: string }[]
  /** Worktrees linked to it (`director link`, done by Start). */
  paths: string[]
}
/** A topic placed in its project, with that project's colour and its open chat, if any. */
export type BacklogTopic = RawTopic & {
  project: string
  root: string | null
  colour?: number
  chat?: { sessionId: string; workspaceId: string; terminalId: string }
}
export type Backlog = { topics: BacklogTopic[]; error: string | null }

/** A wiki page or brain note, as `director notes` prints it. */
export type Note = {
  path: string
  title: string
  type: string
  text: string
  tags: string[]
  at?: number
  /** The hit that links to this page, when the search added it through the graph. */
  via?: string
  /** Added by the worker: the group it is listed under and that group's colour number. */
  group?: string
  colour?: number
}

/** Per day, oldest first, two weeks: chats started, backlog items closed, wiki pages changed, brain notes. */
export type Stats = { days: string[]; chats: number[]; backlog: number[]; wiki: number[]; brain: number[] }

/** A wiki page's graph: the pages it links to, in order, and the pages linking to it. */
export type Links = { out: { path: string; title: string }[]; back: { path: string; title: string }[] }

/** One message as solomail lists it: the inbox's important ones, or search hits. */
export type MailRow = {
  account: string
  id: string
  thread_id?: string
  date: string
  from: string
  subject: string
  snippet?: string
  why?: string[]
  score?: number
  /** How many messages this row stands for: the same sender and subject, folded. */
  count?: number
  colour?: number
}
/** The rest of the inbox, by kind, with what solomail suggests doing. */
export type MailGroup = { group: string; action: string; messages: number }
export type MailList = { mail: MailRow[]; groups: MailGroup[]; fresh: number; boxes: string[] | null; error: string | null }
export type MailMessage = { id: string; date: string; from: string; to: string; subject: string; body: string }

/** An Orca automation as a view shows it; `sections` are the views its prompt belongs to. */
export type ViewLoop = {
  id: string
  name: string
  enabled: boolean
  lastRunAt: number | null
  nextRunAt: number | null
  sections: string[]
  /** The ledger of bets this loop keeps, as `director analytics` names its source. */
  bets: string | null
  program: string | null
  last?: LastRun
  runs?: LastRun[]
  /** Its run tabs still open in Orca, from the board, and how many of them are finished. */
  open?: RunGroup | null
}
export type RawViewLoop = { id: string; name: string; prompt: string; enabled: boolean; lastRunAt?: number; nextRunAt?: number }
/** A loop's last run: its status, when, what it answered, its Claude session and cost. */
export type LastRun = {
  status: string
  at: number
  output: string
  sessionId: string | null
  workspaceId: string | null
  cost: number | null
}
export type RawRun = {
  status: string
  startedAt?: number
  createdAt: number
  outputSnapshot?: { content?: string }
  workspaceId?: string
  usage?: { providerSessionId?: string; estimatedCostUsd?: number }
}
/** `director analytics`: the analytics loop's products, open hypotheses, hit rate and latest journal. */
export type Analytics = {
  date: string | null
  products: {
    name: string
    title: string
    term: string
    now: number | null
    ref: number | null
    ref_is: string
    good: string
    better: boolean | null
    metrics: Record<string, number | string>
  }[]
  open: LoopBet[]
  closed: LoopBet[]
  score: Record<string, { hit: number; miss: number; unknown: number }>
  meta: { open?: number; closed?: number; confirmed?: number; wrong?: number; hit_rate?: number }
  failed: string[]
  alerts: string[]
  journal: string | null
}
/** A loop's bet: what was claimed for which metric, by when, and how it ended. */
export type LoopBet = {
  source: string
  id: string
  product: string
  claim: string
  metric: string
  deadline: string | null
  closed: string | null
  status: 'open' | 'hit' | 'miss' | 'unknown'
  note: string
}

/** solo's last word for the panel (`director say`): a few words, and the things that need him. */
export type SoloSaid = { at: string; line: string; flags: string[] }

/** Mailroom (our own sending app) at a glance: `director mailroom`, read live through the analytics loop. */
export type Mailroom = {
  live: boolean
  error: string | null
  lists: { brand: string; name: string; contacts: number }[]
  signups: { list: string; new: number; confirmed: number }[]
  broadcasts: { name: string; sent_at: string; queued: number | null }[]
  received: { at: string; to: string[] | null; subject: string }[]
  totals: Record<string, number>
  brands: Record<string, Record<string, number | null>>
  health: Record<string, string | null>
  alerts: string[]
}

/** `director close-chat`: the one safe close, shared with every panel that offers it (see harness/bin/director_close.py). */
export type ChatClose = {
  ok: boolean
  error?: string
  dry?: boolean
  chats?: number
  worktree?: string | null
  branch?: string | null
  removed?: boolean
  /** One line for the person: what happens to the worktree, or why it stays. Null: nothing to remove. */
  reason?: string | null
  /** Size of the gitignored files when they alone keep the worktree; confirming deletes them. */
  ignored?: string | null
}
