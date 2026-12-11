// The director's panel: three tabs, one question each. Here: where am I? Decide: what broke and what
// waits on me? Machine: how do the agents work? Every number comes from harness/bin/director.
import { Callout, Heading, IconButton, on, plugin, read, Row, set, Spinner, Stack, Tab, Tabs, Text, type PanelContext } from 'orca'
import { DecideTab } from './decide'
import { HereTab } from './here'
import { MachineTab } from './machine'
import { flash, loadHere, loading, refresh, snap, view } from './state'

const EVERY_MS = 10 * 60 * 1000

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(plugin.on('board.changed', (s) => set(snap, s)))
  // Fires on every tab rename too (agents retitle their tabs all the time): reload only when the
  // focused workspace itself changes.
  let lastWs: string | undefined
  ctx.subscriptions.push(
    on('workspace.changed', (e) => {
      const ws = e.context?.workspaceId
      if (ws === lastWs) return
      lastWs = ws
      void loadHere()
    })
  )
  void loadHere() // fast (well under a second); never waits for the board
  void plugin.request('board.cached').then((s) => {
    if (s.board) set(snap, s)
    void refresh()
  })
  const timer = setInterval(() => {
    void refresh()
    void loadHere()
  }, EVERY_MS)
  ctx.signal.addEventListener('abort', () => clearInterval(timer))
}

export default function Panel() {
  const { board, error } = read(snap)
  const busy = read(loading)
  const note = read(flash)
  const red = (board?.automations ?? []).filter((a) => a.red).length + (board?.runs ?? []).reduce((n, g) => n + g.failed, 0)
  const decide = board?.decisions.length ?? 0
  return (
    <Stack gap="sm">
      <Row justify="between">
        <Row gap="xs">
          <Heading level={3}>Director</Heading>
          {board ? <Text size="xs" muted>{board.at.slice(11, 16)}</Text> : null}
        </Row>
        {busy ? <Spinner label="Refreshing" labelHidden /> : <IconButton icon="refresh" label="Refresh" size="xs" variant="ghost" onPress={() => { void refresh(); void loadHere() }} />}
      </Row>
      {error ? <Callout tone="danger" title="director failed">{error}</Callout> : null}
      {note ? <Text size="xs" tone="accent">{note}</Text> : null}
      <Tabs label="Director views" value={read(view)} onChange={(v) => set(view, v)}>
        <Tab value="Here" label="Here">
          <HereTab />
        </Tab>
        <Tab value="Decide" label={decide ? `Decide · ${decide}` : 'Decide'}>
          {board ? <DecideTab b={board} /> : <Text size="sm" muted>Reading the board…</Text>}
        </Tab>
        <Tab value="Machine" label={red ? `Machine · ${red} red` : 'Machine'}>
          {board ? <MachineTab b={board} /> : <Text size="sm" muted>Reading the board…</Text>}
        </Tab>
      </Tabs>
    </Stack>
  )
}
