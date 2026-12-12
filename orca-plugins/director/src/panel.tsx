// The director's panel: three tabs, one question each. Here: where am I? Decide: what broke and what
// waits on me? Machine: how do the agents work? Every number comes from harness/bin/director.
import {
  Box,
  Callout,
  Heading,
  IconButton,
  on,
  plugin,
  read,
  RelativeTime,
  Row,
  set,
  Stack,
  Tab,
  Tabs,
  Text,
  type PanelContext
} from 'orca'
import { DecideTab } from './decide'
import { HereTab } from './here'
import { dot } from './ui'
import { MachineTab } from './machine'
import { flash, fromCache, going, here, loadHere, loading, refresh, reloadAll, snap, view } from './state'

const EVERY_MS = 10 * 60 * 1000

export function setup(ctx: PanelContext): void {
  ctx.subscriptions.push(plugin.on('board.changed', (s) => set(snap, s)))
  // Fires on every tab rename too (agents retitle their tabs all the time), and with no workspace
  // when focus leaves them all (a side chat): reload only when another workspace is focused.
  let target: string | undefined
  ctx.subscriptions.push(
    on('workspace.changed', (e) => {
      const ws = e.context?.workspaceId
      if (!ws || ws === (target ?? read(here)?.workspaceId)) return // target: the last one asked for
      target = ws
      if (!fromCache(ws)) set(going, e.context?.displayName || 'the new tab') // seen before: shown at once
      void loadHere()
    })
  )
  void loadHere() // fast (well under a second); never waits for the board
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
  const to = read(going)
  const red = board?.totals.red ?? 0
  const [project, worktree] = (read(here)?.where ?? '').split(' · ')
  const decide = board?.decisions.length ?? 0
  return (
    <Stack gap="sm">
      {/* Where am I: the focused project, the first thing looked for, so it heads every tab on its
          own tinted plate. Below it one fixed status line: plain text of one height, and the refresh
          button never swapped for a spinner, so nothing changes size. */}
      <Box border="accent" radius="md" paddingX="sm" paddingY="xs" direction="column" gap="none">
        <Heading level={1}>{project ? `${dot(project)} ${project}` : 'No workspace'}</Heading>
        <Text size="sm" muted truncate>
          {worktree || '\u00a0' /* the line stays, so the plate keeps its height */}
        </Text>
      </Box>
      <Row justify="between">
        {to !== null || note || busy ? (
          <Text size="xs" tone="accent" truncate>
            {to !== null ? `Opening ${to}…` : note || 'Refreshing…'}
          </Text>
        ) : at ? (
          <RelativeTime at={at} format="short" muted />
        ) : (
          <Text size="xs" muted>
            Director
          </Text>
        )}
        <IconButton icon="refresh" label="Refresh" size="xs" variant="ghost" disabled={busy || to !== null} onPress={reloadAll} />
      </Row>
      {error ? (
        <Callout tone="danger" title="director failed">
          {error}
        </Callout>
      ) : null}
      <Tabs label="Director views" value={read(view)} onChange={(v) => set(view, v)}>
        <Tab value="Here" label="Here">
          <HereTab />
        </Tab>
        <Tab value="Decide" label={decide ? `Decide · ${decide}` : 'Decide'}>
          {board ? (
            <DecideTab b={board} />
          ) : (
            <Text size="sm" muted>
              Reading the board…
            </Text>
          )}
        </Tab>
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
