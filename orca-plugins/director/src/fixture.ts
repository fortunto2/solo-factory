// A made-up board in the shape of `director --json`, for check and tests.
import type { Board } from './protocol'

const now = Date.UTC(2026, 11, 11, 9, 0)

export const board: Board = {
  at: '2026-12-11T12:00+03:00',
  loops: [
    {
      loop: 'refactor-loop',
      trust: 'act-and-report',
      attempts_24h: 12,
      improved: 9,
      reverted: 1,
      metric: null
    },
    {
      loop: 'docs-loop',
      trust: 'propose',
      attempts_24h: 6,
      improved: 5,
      reverted: 1,
      metric: { key: 'broken_links', baseline: 40, last: 31, good: 'down' }
    }
  ],
  decisions: [
    {
      late: 6,
      ref: 'payments-eu',
      what: 'Pick the payment provider for EU: two quotes are in',
      due: '2026-11-05',
      age: 22,
      fallback: 'nothing set, 2026-11-26',
      topic: 'payments-eu',
      cmd: 'director show payments-eu'
    },
    {
      late: 0,
      ref: '2026-12-10#12',
      what: 'analytics counter missing on 2 pages',
      due: null,
      age: 1,
      fallback: 'add the counter in the next run, 2026-12-17',
      topic: null,
      cmd: 'asks | grep -F -- "2026-12-10#12"'
    }
  ],
  asks_total: 12,
  totals: { kept: 14, back: 2, red: 1, run_tabs: 3 },
  windows: {
    loops: 'last 24 h',
    bets: 'resolve within 3 days',
    brain: 'today, yesterday'
  },
  brain: [
    {
      kind: 'handoff',
      title: 'Release 1.1 blocked on store privacy labels',
      path: '3-inbox/x.md'
    }
  ],
  bets: [
    {
      id: 'h017',
      product: 'shop',
      claim: 'one-page checkout lifts completion',
      good: 'up',
      deadline: '2026-12-13',
      overdue: false,
      baseline: 58,
      current: 63
    },
    {
      id: 'h013',
      product: 'docs',
      claim: 'docs search cuts support tickets',
      good: 'up',
      deadline: '2026-12-10',
      overdue: true,
      baseline: 8.4,
      current: 6.9
    }
  ],
  runs: [
    {
      automation_id: 'a2',
      name: 'Nightly tests',
      done: 2,
      failed: 0,
      working: 1,
      closable: 2,
      tabs: [
        { handle: 't3', run: 24 },
        { handle: 't2', run: 23 },
        { handle: 't1', run: 22 }
      ]
    }
  ],
  automations: [
    {
      id: 'a1',
      name: 'Dependency updates',
      last_run: now - 20 * 3600e3,
      red: true,
      why: 'watchTimedOut'
    },
    {
      id: 'a2',
      name: 'Nightly tests',
      last_run: now - 600e3,
      red: false,
      why: ''
    }
  ]
}

/** A director with no loops, bets or notes, but a metrics bar and an always-on agent. */
export const agentBoard: Board = {
  at: '2026-12-11T12:00+03:00',
  decisions: board.decisions,
  asks_total: 7,
  totals: { red: 0, run_tabs: 0 },
  windows: {},
  views: ['Chats', 'Backlog'],
  metrics: [
    { key: 'loss', label: 'Loss', value: 5.2, baseline: 5.8, good: 'down' },
    { key: 'red', label: 'Red', value: 1, tone: 'bad' },
    { key: 'watches', label: 'Watches', value: 12 }
  ],
  box: {
    name: 'Night box',
    synced_at: now - 1800e3,
    note: 'one job failed',
    proposals: [{ title: 'Raise the retry budget of the sync job' }],
    limits: [{ side: 'box', five_hour: 20, seven_day: 31 }],
    jobs: [
      { id: 'ops/sync', title: 'Data sync', when: 'daily 06:00', last_run: now - 3 * 3600e3, status: 'red', why: 'exit 1: token expired' },
      {
        id: 'ops/deps',
        title: 'Dependency updates',
        when: 'Mon 08:00',
        last_run: now - 4 * 86400e3,
        status: 'held',
        why: 'five_hour at 70%, needs 40%'
      },
      { id: 'ops/backup', title: 'Backups', when: 'daily 02:00', last_run: now - 7 * 3600e3, status: 'ok', why: '' }
    ]
  },
  automations: [],
  runs: []
}
