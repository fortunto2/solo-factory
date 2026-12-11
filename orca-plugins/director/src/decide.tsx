// Tab "Decide": what broke, then the top of the asks queue, one line each; a press opens a row.
import { Box, Button, read, RelativeTime, Row, set, Stack, Text } from 'orca'
import type { Board, Decision } from './protocol'
import { copy, openRow, openTopic, runAutomation } from './state'
import { clip, Section } from './ui'

function Broken({ b }: { b: Board }) {
  const red = (b.automations ?? []).filter((a) => a.red)
  const loops = b.loops.reduce((n, l) => n + l.improved, 0)
  const back = b.loops.reduce((n, l) => n + l.reverted, 0)
  return (
    <Stack gap="xs">
      {red.map((a) => (
        <Row justify="between" gap="xs">
          <Stack gap="none">
            <Text size="sm" tone="danger" weight="semibold">{`${a.name}: did not finish`}</Text>
            <Text size="xs" muted>
              {`${a.why} · last `}
              {a.last_run ? <RelativeTime at={a.last_run} format="short" muted /> : 'never'}
            </Text>
          </Stack>
          <Button size="xs" variant="outline" onPress={() => runAutomation(a.id, a.name)}>Run now</Button>
        </Row>
      ))}
      <Text size="xs" tone="success">
        {`${red.length ? 'Other loops fine' : 'Nothing broke'}: ${loops} changes kept, ${back} rolled back in 24 h`}
      </Text>
    </Stack>
  )
}

function Row1({ d }: { d: Decision }) {
  const open = read(openRow) === d.ref
  const fallback = d.default ? `${d.default}${d.expires ? `, ${d.expires}` : ''}` : d.expires ? `the loop applies its default after ${d.expires}` : 'nothing set'
  return (
    <Box border radius="sm" paddingX="xs" direction="column" gap="none">
      <Row gap="xs">
        <Text size="xs" tone={d.late ? 'danger' : 'warning'} weight="semibold">{d.late ? `${d.late}d` : d.due ? d.due.slice(5) : `${d.age}d`}</Text>
        <Button variant="ghost" size="sm" tooltip={d.late ? `${d.late} days late: ${d.what}` : d.what} onPress={() => set(openRow, open ? null : d.ref)}>
          {clip(d.what, 40)}
        </Button>
      </Row>
      {open ? (
        <Stack gap="xs">
          <Text size="xs">{d.what}</Text>
          <Text size="xs" muted>{`If you do nothing: ${fallback}`}</Text>
          <Row gap="xs">
            {d.topic ? <Button size="xs" icon="terminal" onPress={() => openTopic(d.topic as string)}>Open topic</Button> : null}
            <Button size="xs" variant="outline" icon="copy" tooltip={d.cmd} onPress={() => copy(d)}>Copy command</Button>
          </Row>
        </Stack>
      ) : null}
    </Box>
  )
}

export function DecideTab({ b }: { b: Board }) {
  return (
    <Stack gap="md">
      <Broken b={b} />
      <Stack gap="xs">
        <Section title="Decide" note={`${b.decisions.length} of ${b.asks_total} waiting`} />
        {b.decisions.map((d) => <Row1 d={d} />)}
      </Stack>
    </Stack>
  )
}
