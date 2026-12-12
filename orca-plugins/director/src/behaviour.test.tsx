// How the panel behaves while Orca is busy: tab renames, focus leaving every workspace, presses.
import { assert, mockHost, mount, test } from 'orca/testing'
import { board, hereLinked } from './fixture'
import * as panel from './panel'

const snap = { board, at: 1, error: null }
const ctx = (workspaceId?: string) => ({ context: { workspaceId, branch: 'main', displayName: 'x', terminals: [] } })

test('renames and an unfocused window neither reload Here nor grey the sessions', async () => {
  let loads = 0
  const host = mockHost({
    requests: { 'board.cached': () => snap, 'board.refresh': () => snap, 'here.get': () => (loads++, hereLinked) }
  })
  const view = await mount(panel, { host })
  const first = loads
  for (let i = 0; i < 5; i++) await view.emit('workspace.changed', ctx('w1')) // renames in the same workspace
  await view.emit('workspace.changed', { context: null }) // focus left every workspace
  await view.emit('workspace.changed', ctx(undefined))
  assert.equal(loads, first)
  const row = view.find({ type: 'ListItem', label: /^One-page form/ })
  assert.ok(row && !row.disabled)
  await view.unmount()
})

test('a switch to another workspace loads it once and then enables the rows', async () => {
  let loads = 0
  const host = mockHost({
    requests: { 'board.cached': () => snap, 'board.refresh': () => snap, 'here.get': () => (loads++, hereLinked) }
  })
  const view = await mount(panel, { host })
  const first = loads
  await view.emit('workspace.changed', ctx('w2'))
  assert.equal(loads, first + 1)
  const row = view.find({ type: 'ListItem', label: /^One-page form/ })
  assert.ok(row && !row.disabled)
  await view.unmount()
})

test('a folded automation opens on press and shows its runs', async () => {
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => ({
        ...hereLinked,
        sessions: [
          ...hereLinked.sessions,
          {
            sessionId: 'r1',
            agent: 'claude',
            title: 'Nightly run 24',
            workspaceId: 'w1',
            where: 'checkout-redesign',
            updatedAt: 1,
            running: false,
            automation: 'Nightly tests'
          }
        ]
      })
    }
  })
  const view = await mount(panel, { host })
  assert.equal(view.find({ label: 'Nightly run 24' }), null)
  await view.press({ text: 'Nightly tests' })
  assert.ok(view.find({ label: 'Nightly run 24' }))
  await view.unmount()
})

test('a workspace seen before shows at once on return, while its fresh answer loads', async () => {
  let ws = 'w1'
  let hold = false
  let release = () => {}
  const answer = () => ({ ...hereLinked, workspaceId: ws })
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => (hold ? new Promise((done) => (release = () => done(answer()))) : answer())
    }
  })
  const view = await mount(panel, { host }) // w1 seen
  ws = 'w2'
  await view.emit('workspace.changed', ctx('w2')) // w2 seen
  ws = 'w1'
  hold = true // w1's fresh answer waits: what shows meanwhile is the cache, with no "Opening"
  const back = view.emit('workspace.changed', ctx('w1'))
  await new Promise((r) => setTimeout(r, 20))
  assert.equal(view.find({ text: /^Opening/ }), null)
  assert.ok(view.find({ type: 'ListItem', label: /^One-page form/ }))
  release()
  await back
  await view.unmount()
})
