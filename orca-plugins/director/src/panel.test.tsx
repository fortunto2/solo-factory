import { assert, mockHost, mount, test } from 'orca/testing'
import { board } from './fixture'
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
