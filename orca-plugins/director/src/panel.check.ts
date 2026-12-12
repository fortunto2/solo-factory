// `orca plugin check` renders the panel once per scenario with the worker's requests stubbed by a
// made-up board, so check never runs the real director or touches Orca's tabs.
import { defineCheck } from 'orca/testing'
import { board } from './fixture'

const snap = { board, at: Date.UTC(2026, 11, 11, 9, 0), error: null }
const base = { 'board.cached': () => snap, 'board.refresh': () => snap }

export default defineCheck({
  decide: { persisted: { plugin: { view: 'Decide' } }, requests: base },
  machine: { persisted: { plugin: { view: 'Machine' } }, requests: base },
  failing: {
    requests: { ...base, 'board.refresh': () => ({ ...snap, error: 'python3: director: No such file' }) }
  }
})
