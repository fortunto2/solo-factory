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
  await view.press({ text: '● One-page form, step 2 merged' })
  assert.deepEqual(opened, ['s1'])
  assert.deepEqual(view.errors, [])
  await view.unmount()
})

test('an unlinked tab offers to link it', async () => {
  const linked: string[] = []
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => hereBare,
      'topic.link': ({ topic }: { topic: string }) => (linked.push(topic), { ok: true })
    }
  })
  const view = await mount(panel, { host })
  await view.select({ label: 'Link to topic' }, 'docs-search')
  assert.deepEqual(linked, ['docs-search'])
  await view.unmount()
})

test('Machine collects a run group', async () => {
  const got: string[] = []
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
      'here.get': () => hereLinked,
      'runs.collect': ({ automationId }: { automationId: string }) => (got.push(automationId), { ok: true, closed: 2, note: '3-inbox/x.md' })
    }
  })
  const view = await mount(panel, { host, persisted: { plugin: { view: 'Machine' } } })
  await view.press({ text: 'Collect and close 2' })
  assert.deepEqual(got, ['a2'])
  assert.deepEqual(view.errors, [])
  await view.unmount()
})
