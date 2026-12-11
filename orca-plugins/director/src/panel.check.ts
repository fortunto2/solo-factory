// `orca plugin check` renders the panel once per scenario with the worker's requests stubbed by a
// made-up board, so check never runs the real director or touches Orca's tabs.
import { defineCheck } from 'orca/testing'
import { board, hereBare, hereLinked } from './fixture'

const snap = { board, at: Date.UTC(2026, 11, 11, 9, 0), error: null }
const base = { 'board.cached': () => snap, 'board.refresh': () => snap }

export default defineCheck({
  here: { requests: { ...base, 'here.get': () => hereLinked } },
  unlinked: { requests: { ...base, 'here.get': () => hereBare } },
  decide: {
    persisted: { plugin: { view: 'Decide' } },
    requests: { ...base, 'here.get': () => hereLinked }
  },
  machine: {
    persisted: { plugin: { view: 'Machine' } },
    requests: { ...base, 'here.get': () => hereLinked }
  },
  failing: {
    requests: {
      ...base,
      'board.refresh': () => ({
        ...snap,
        error: 'python3: director: No such file'
      }),
      'here.get': () => hereBare
    }
  }
})
