import { assert, mockHost, mount, test } from 'orca/testing'
import { agentBoard, board } from './fixture'
import * as panel from './panel'

const snap = { board, at: 1, error: null }

test('Machine collects a run group', async () => {
  const got: string[] = []
  const host = mockHost({
    requests: {
      'board.cached': () => snap,
      'board.refresh': () => snap,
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

test('A board without loops draws the agent tab and a Machine with no loops', async () => {
  const s = { board: agentBoard, at: 1, error: null }
  const host = mockHost({ requests: { 'board.cached': () => s, 'board.refresh': () => s } })
  const view = await mount(panel, { host, persisted: { plugin: { view: 'Agent' } } })
  assert.ok(view.find({ text: 'Not doing today' }))
  assert.ok(view.find({ text: /token expired/ }))
  assert.ok(view.find({ text: 'Loss 5.2 (from 5.8)' }))
  assert.deepEqual(view.errors, [])
  await view.unmount()
  const machine = await mount(panel, { host, persisted: { plugin: { view: 'Machine' } } })
  assert.equal(machine.find({ text: 'Loops' }), null)
  assert.deepEqual(machine.errors, [])
  await machine.unmount()
})
