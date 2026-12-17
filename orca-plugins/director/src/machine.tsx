// Tab "Machine": how the agents work, for when you want to look. Loops, the run tabs automations
// left open (collect and close), bets, notes between agents; a section the board lacks is not
// drawn. Orca's Automations page keeps schedules.
import { Box, Button, Row, Stack, Table, Text } from 'orca'
import type { Board, RunGroup } from './protocol'
import { collect, showTab } from './state'
import { arrow, plural, Section } from './ui'

function Runs({ g }: { g: RunGroup }) {
  const newest = g.tabs[0]
  const state = [g.failed ? `${g.failed} failed` : '', g.working ? `${g.working} working` : '', g.done ? `${g.done} done` : '']
    .filter(Boolean)
    .join(', ')
  return (
    <Box border radius="sm" padding="xs" direction="column" gap="xs">
      <Row justify="between" gap="xs">
        <Text size="sm" weight="semibold" truncate tone={g.failed ? 'danger' : undefined}>
          {g.name}
        </Text>
        <Text size="xs" muted>
          {plural(g.tabs.length, 'tab')}
        </Text>
      </Row>
      <Text size="xs" muted>{`${state}; newest is run ${newest.run}`}</Text>
      <Row gap="xs">
        {g.closable ? (
          <Button size="xs" onPress={() => collect(g.automation_id, g.name)}>{`Collect and close ${g.closable}`}</Button>
        ) : null}
        <Button size="xs" variant="outline" onPress={() => showTab(newest.handle)}>
          Open newest
        </Button>
      </Row>
    </Box>
  )
}

export function MachineTab({ b }: { b: Board }) {
  const runs = b.runs ?? []
  const open = b.totals.run_tabs ?? 0
  return (
    <Stack gap="md">
      {b.loops ? (
        <Stack gap="xs">
          <Section title="Loops" note={b.windows.loops} />
          <Table
            label="Loops"
            columns={[
              { key: 'loop', label: 'Loop', minWidth: 'xs' },
              { key: 'day', label: 'Kept / back', width: 'sm', align: 'end' },
              {
                key: 'metric',
                label: 'Metric',
                width: 'md',
                align: 'end',
                hideBelow: 'sm'
              }
            ]}
            rows={b.loops.map((l) => ({
              key: l.loop,
              cells: {
                loop: `${l.loop} · ${l.trust}`,
                day: `${l.improved} / ${l.reverted} of ${l.attempts_24h}`,
                metric: l.metric ? arrow(l.metric) : '—'
              }
            }))}
          />
        </Stack>
      ) : null}

      <Stack gap="xs">
        <Section title="Run tabs" note={open ? `${open} open from automations` : 'none open'} />
        {runs.map((g) => (
          <Runs g={g} />
        ))}
        <Text size="xs" muted>
          Collect writes the runs' final reports into one inbox note, then closes the done tabs; the newest stays.
        </Text>
      </Stack>

      {b.bets ? (
        <Stack gap="xs">
          <Section title="Bets" note={b.windows.bets} />
          <Table
            label="Bets"
            emptyText="No bet resolves soon"
            columns={[
              { key: 'due', label: 'Due', width: 'xs' },
              { key: 'bet', label: 'Bet', minWidth: 'sm' },
              { key: 'value', label: 'Now / start', width: 'sm', align: 'end' }
            ]}
            rows={b.bets.map((x) => ({
              key: x.id,
              cells: {
                due: `${x.overdue ? '! ' : ''}${x.deadline.slice(5)}`,
                bet: `${x.product}: ${x.claim}`,
                value: arrow({
                  key: x.id,
                  baseline: x.baseline,
                  last: x.current,
                  good: x.good
                })
              }
            }))}
          />
        </Stack>
      ) : null}

      {b.brain ? (
        <Stack gap="xs">
          <Section title="Notes between agents" note={b.windows.brain} />
          <Table
            label="Notes between agents"
            emptyText="No decision or handoff today"
            maxHeight="md"
            columns={[
              { key: 'kind', label: 'Kind', width: 'sm' },
              { key: 'title', label: 'Note', minWidth: 'sm' }
            ]}
            rows={b.brain.map((n) => ({
              key: n.path,
              cells: { kind: n.kind, title: n.title }
            }))}
          />
        </Stack>
      ) : null}
    </Stack>
  )
}
