// Tab for an always-on agent (the board's `box`): what it did and what it is not doing today, and
// why. Drawn only when the director prints a `box`; the numbers and verdicts are the CLI's.
import { Badge, Box, RelativeTime, Row, Stack, Table, Text } from 'orca'
import type { AgentJob, AlwaysOn, Gauge } from './protocol'
import { clip, Section } from './ui'

const TONE = { red: 'danger', late: 'warning', never: 'warning', held: 'neutral', ok: 'success' } as const
const SAYS = { red: 'failed', late: 'late', never: 'not run', held: 'held', ok: 'ok' } as const

function NotDoing({ j }: { j: AgentJob }) {
  return (
    <Box border radius="sm" paddingX="xs" direction="column" gap="none">
      <Row gap="xs">
        <Badge tone={TONE[j.status]}>{SAYS[j.status]}</Badge>
        <Text size="sm" weight="semibold" truncate>
          {j.title}
        </Text>
      </Row>
      <Text size="xs" muted>
        {`${j.when} · last `}
        {j.last_run ? <RelativeTime at={j.last_run} format="short" muted /> : 'never'}
      </Text>
      {j.why ? <Text size="xs">{j.why}</Text> : null}
    </Box>
  )
}

export function AgentTab({ a }: { a: AlwaysOn }) {
  const off = a.jobs.filter((j) => j.status !== 'ok')
  const ok = a.jobs.filter((j) => j.status === 'ok')
  const day = Date.now() - 24 * 3600 * 1000
  const today = ok.filter((j) => (j.last_run ?? 0) > day)
  return (
    <Stack gap="md">
      <Stack gap="xs">
        <Row justify="between">
          <Text size="sm" weight="semibold">
            {a.name}
          </Text>
          <Text size="xs" muted>
            {'synced '}
            {a.synced_at ? <RelativeTime at={a.synced_at} format="short" muted /> : 'never'}
          </Text>
        </Row>
        {a.note ? (
          <Text size="xs" muted>
            {clip(a.note, 200)}
          </Text>
        ) : null}
        <Text size="xs" tone={off.length ? 'warning' : 'success'}>
          {`${today.length} jobs ran ok in 24 h, ${ok.length} of ${a.jobs.length} fine; ${a.proposals.length} proposals open`}
        </Text>
      </Stack>

      <Stack gap="xs">
        <Section title="Not doing today" note={off.length ? `${off.length} jobs` : 'all on schedule'} />
        {off.map((j) => (
          <NotDoing j={j} />
        ))}
      </Stack>

      <Stack gap="xs">
        <Section title="Proposals" note="waiting for your review" />
        <Table
          label="Proposals"
          emptyText="No proposal open"
          columns={[{ key: 'title', label: 'Proposal', minWidth: 'sm' }]}
          rows={a.proposals.map((p, i) => ({ key: String(i), cells: { title: p.title } }))}
        />
      </Stack>

      <Stack gap="xs">
        <Section title="Ran today" note="last run in 24 h" />
        <Table
          label="Ran today"
          emptyText="Nothing ran in 24 h"
          maxHeight="md"
          columns={[
            { key: 'job', label: 'Job', minWidth: 'sm' },
            { key: 'when', label: 'Schedule', width: 'sm', hideBelow: 'sm' }
          ]}
          rows={today.map((j) => ({ key: j.id, cells: { job: j.title, when: j.when } }))}
        />
      </Stack>

      {a.limits?.length ? (
        <Text size="xs" muted>
          {'Limits: ' + a.limits.map((l) => `${l.side} ${l.five_hour ?? '?'}% of 5 h, ${l.seven_day ?? '?'}% of the week`).join('; ')}
        </Text>
      ) : null}
    </Stack>
  )
}

const BAR_TONE = { ok: 'success', warn: 'warning', bad: 'danger' } as const

/** The metrics bar: one badge per number, coloured by the CLI's verdict, its start beside it. */
export function Metrics({ m }: { m: Gauge[] }) {
  return (
    <Row gap="xs" wrap>
      {m.map((g) => (
        <Badge tone={g.tone ? BAR_TONE[g.tone] : 'neutral'}>
          {`${g.label} ${g.value ?? '–'}${g.baseline != null && g.baseline !== g.value ? ` (from ${g.baseline})` : ''}`}
        </Badge>
      ))}
    </Row>
  )
}
