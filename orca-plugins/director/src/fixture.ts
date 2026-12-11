// A made-up board in the shape of `director --json`, for check and tests.
import type { Board, Here } from './protocol'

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

export const hereLinked: Here = {
  workspaceId: 'w1',
  path: '/repo/checkout-redesign',
  worktree: 'checkout-redesign',
  parent: 'main',
  above: [],
  where: null,
  topics: [],
  topic: {
    id: 'checkout',
    title: 'Faster checkout on mobile',
    why: 'Half of the carts are dropped on step 2',
    ball: 'you',
    next: 'You: approve the one-page form',
    links: [{ id: 'payments-eu', title: 'EU payments' }]
  },
  sessions: [
    {
      sessionId: 's1',
      agent: 'claude',
      title: 'One-page form, step 2 merged',
      workspaceId: 'w1',
      terminalId: 't9',
      state: 'working',
      where: 'checkout-redesign',
      updatedAt: now,
      running: true
    },
    {
      sessionId: 's2',
      agent: 'claude',
      title: 'Nightly tests: run 24',
      workspaceId: 'w2',
      where: 'main',
      updatedAt: now - 120e3,
      running: false
    }
  ]
}

export const hereBare: Here = {
  ...hereLinked,
  topic: null,
  worktree: 'docs-site',
  parent: null,
  above: [],
  where: null,
  topics: [
    { id: 'docs-search', title: 'Search for the docs' },
    { id: 'checkout', title: 'Faster checkout on mobile' }
  ]
}
