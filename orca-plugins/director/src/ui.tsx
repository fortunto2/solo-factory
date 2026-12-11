// Small pieces every tab uses.
import { Row, Text, type Tone } from 'orca'
import type { Metric } from './protocol'

export const clip = (t: string, n: number): string => (t.length > n ? t.slice(0, n - 1) + '…' : t)
const fmt = (n: number): string => (Number.isInteger(n) ? String(n) : n.toFixed(1))

export function arrow(m: Metric): { text: string; tone: Tone } {
  if (m.last === null) return { text: `${m.key} ${fmt(m.baseline)} (start)`, tone: 'neutral' }
  const d = m.last - m.baseline
  if (d === 0) return { text: `${m.key} ${fmt(m.last)} = start`, tone: 'neutral' }
  const good = (d < 0) === (m.good === 'down')
  return { text: `${fmt(m.last)} ${d > 0 ? '▲' : '▼'} ${fmt(m.baseline)}`, tone: good ? 'success' : 'danger' }
}

export function Section({ title, note }: { title: string; note?: string }) {
  return (
    <Row justify="between">
      <Text size="sm" weight="semibold">{title}</Text>
      {note ? <Text size="xs" muted>{note}</Text> : null}
    </Row>
  )
}
