// A made-up board in the shape of `director --json`, for check and tests.
import type { Board, Here } from './protocol'

const now = Date.UTC(2026, 11, 11, 9, 0)

export const board: Board = {
  at: '2026-12-11T12:00+03:00',
  loops: [
    { loop: 'refactor-loop', trust: 'act-and-report', attempts_24h: 12, improved: 9, reverted: 1, items: ['refactor#1'], metric: null },
    { loop: 'docs-loop', trust: 'propose', attempts_24h: 6, improved: 5, reverted: 1, items: [], metric: { key: 'broken_links', baseline: 40, last: 31, good: 'down' } }
  ],
  decisions: [
    {
      late: 6, ref: 'payments-eu', source: 'registry', what: 'Pick the payment provider for EU: two quotes are in',
      why: null, due: '2026-11-05', since: '2026-11-19', age: 22, default: null, expires: '2026-11-26',
      topic: 'payments-eu', cmd: 'task show payments-eu'
    },
    {
      late: 0, ref: '2026-12-10#12', source: 'digest', what: 'analytics counter missing on 2 pages',
      why: null, due: null, since: '2026-12-10', age: 1, default: 'add the counter in the next run', expires: '2026-12-17',
      topic: null, cmd: 'asks | grep -F -- "2026-12-10#12"'
    }
  ],
  asks_total: 12,
  asks_made: '2026-12-10T21:51:24+03:00',
  hidden: 10,
  expired: 1,
  brain: [{ kind: 'handoff', title: 'Release 1.1 blocked on store privacy labels', path: '3-inbox/x.md', date: '2026-12-11' }],
  bets: [
    { id: 'h017', product: 'shop', claim: 'one-page checkout lifts completion', metric: 'shop.checkout.completion', good: 'up', deadline: '2026-12-13', overdue: false, baseline: 58, current: 63 },
    { id: 'h013', product: 'docs', claim: 'docs search cuts support tickets', metric: 'docs.tickets_per_day', good: 'up', deadline: '2026-12-10', overdue: true, baseline: 8.4, current: 6.9 }
  ],
  runs: [
    { automation_id: 'a2', name: 'Nightly tests', done: 2, failed: 0, working: 1, closable: 2, tabs: [
      { handle: 't3', run: 24, status: 'running', started: now, title: 'run 24' },
      { handle: 't2', run: 23, status: 'completed', started: now - 3600e3, title: 'run 23' },
      { handle: 't1', run: 22, status: 'completed', started: now - 7200e3, title: 'run 22' }] }
  ],
  automations: [
    { id: 'a1', name: 'Dependency updates', last_run: now - 20 * 3600e3, status: 'dispatch_failed', precheck_exit: null, period_s: 86400, red: true, why: 'watchTimedOut' },
    { id: 'a2', name: 'Nightly tests', last_run: now - 600e3, status: 'completed', precheck_exit: 0, period_s: 3600, red: false, why: '' }
  ]
}

export const hereLinked: Here = {
  workspaceId: 'w1', path: '/repo/checkout-redesign', worktree: 'checkout-redesign', parent: 'main', topics: [],
  topic: { id: 'checkout', title: 'Faster checkout on mobile', why: 'Half of the carts are dropped on step 2', ball: 'you', next: 'You: approve the one-page form', links: [{ id: 'payments-eu', title: 'EU payments' }] },
  sessions: [
    { sessionId: 's1', agent: 'claude', title: 'One-page form, step 2 merged', workspaceId: 'w1', where: 'checkout-redesign', updatedAt: now, running: true },
    { sessionId: 's2', agent: 'claude', title: 'Nightly tests: run 24', workspaceId: 'w2', where: 'main', updatedAt: now - 120e3, running: false }
  ]
}

export const hereBare: Here = {
  ...hereLinked, topic: null, worktree: 'docs-site', parent: null,
  topics: [{ id: 'docs-search', title: 'Search for the docs' }, { id: 'checkout', title: 'Faster checkout on mobile' }]
}
