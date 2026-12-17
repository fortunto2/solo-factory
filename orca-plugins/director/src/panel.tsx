// The director's panel: tabs, one question each. Decide: what broke and what waits on me? The
// always-on agent's tab (when the board has a `box`): what it did and is not doing today. Machine:
// how do the agents work? A metrics bar on top when the board has `metrics`. Every number comes
// from the director CLI. Where am I and which chat next is the Sessions panel (sessions.html): it
// needs the pointer and real colours.
import { Callout, IconButton, plugin, read, RelativeTime, Row, set, Stack, Tab, Tabs, Text, type PanelContext } from 'orca'
import { AgentTab, Metrics } from './agent'
import { DecideTab } from './decide'
import { MachineTab } from './machine'
import { flash, loading, refresh, reloadAll, snap, view } from './state'

const EVERY_MS = 10 * 60 * 1000

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(plugin.on('board.changed', (s) => set(snap, s)))
  void plugin.request('board.cached').then((s) => {
    if (s.board) set(snap, s)
    void refresh()
  })
  const timer = setInterval(reloadAll, EVERY_MS)
  ctx.signal.addEventListener('abort', () => clearInterval(timer))
}

export default function Panel() {
  const { board, at, error } = read(snap)
  const busy = read(loading)
  const note = read(flash)
  const red = board?.totals.red ?? 0
  const decide = board?.decisions.length ?? 0
  const agent = board?.box
  const off = agent ? agent.jobs.filter((j) => j.status !== 'ok').length : 0
  return (
    <Stack gap="sm">
      <Row justify="between">
        {note || busy ? (
          <Text size="xs" tone="accent" truncate>
            {note || 'Refreshing…'}
          </Text>
        ) : at ? (
          <RelativeTime at={at} format="short" muted />
        ) : (
          <Text size="xs" muted>
            Director
          </Text>
        )}
        <IconButton icon="refresh" label="Refresh" size="xs" variant="ghost" disabled={busy} onPress={reloadAll} />
      </Row>
      {error ? (
        <Callout tone="danger" title="director failed">
          {error}
        </Callout>
      ) : null}
      {board?.metrics?.length ? <Metrics m={board.metrics} /> : null}
      <Tabs label="Director views" value={read(view)} onChange={(v) => set(view, v)}>
        <Tab value="Decide" label={decide ? `Decide · ${decide}` : 'Decide'}>
          {board ? (
            <DecideTab b={board} />
          ) : (
            <Text size="sm" muted>
              Reading the board…
            </Text>
          )}
        </Tab>
        {agent ? (
          <Tab value="Agent" label={off ? `${agent.name} · ${off}` : agent.name}>
            <AgentTab a={agent} />
          </Tab>
        ) : null}
        <Tab value="Machine" label={red ? `Machine · ${red} red` : 'Machine'}>
          {board ? (
            <MachineTab b={board} />
          ) : (
            <Text size="sm" muted>
              Reading the board…
            </Text>
          )}
        </Tab>
      </Tabs>
    </Stack>
  )
}
