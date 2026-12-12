import { assert, mockHost, mount, test } from 'orca/testing'
import { board, hereBare, hereLinked } from './fixture'
import * as panel from './panel'

const snap = { board, at: 1, error: null }

test('Here shows the topic of the focused tab and opens a session', async () => {
  const opened: string[] = []
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => hereLinked,
      'session.open': ({ sessionId }: { sessionId: string }) => (opened.push(sessionId), { ok: true })
    }
  })
  const view = await mount(panel, { host })
  assert.ok(view.find({ text: 'Faster checkout on mobile' }))
  await view.selectItem({ type: 'Tree' }, 's:s1') // an arrow key landing on it
  assert.deepEqual(opened, []) // not yet: quick arrow presses pass over rows
  await new Promise((r) => setTimeout(r, 400))
  assert.deepEqual(opened, ['s1']) // a pause opens it
  assert.deepEqual(view.errors, [])
  await view.unmount()
})

test('a tab without a task shows only its sessions, framed by workspace', async () => {
  const host = mockHost({ requests: { 'board.cached': () => snap, 'board.refresh': () => snap, 'here.get': () => hereBare } })
  const view = await mount(panel, { host })
  assert.equal(view.find({ text: 'THIS TAB WORKS ON' }), null)
  const items = view.find({ type: 'Tree' })?.props.items as { description?: string }[]
  assert.ok(items.some((i) => i.description === 'you are here'))
  assert.deepEqual(view.errors, [])
  await view.unmount()
})

test('Machine collects a run group', async () => {
  const got: string[] = []
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => hereLinked,
      'runs.collect': ({ automationId }: { automationId: string }) => (
        got.push(automationId),
        { ok: true, closed: 2, note: '3-inbox/x.md' }
      )
    }
  })
  const view = await mount(panel, {
    host,
    persisted: { plugin: { view: 'Machine' } }
  })
  await view.press({ text: 'Collect and close 2' })
  assert.deepEqual(got, ['a2'])
  assert.deepEqual(view.errors, [])
  await view.unmount()
})
