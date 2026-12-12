// Small pieces every tab uses.
import { Row, Text, type BoxProps } from 'orca'
import type { Metric } from './protocol'

export const clip = (t: string, n: number): string => (t.length > n ? t.slice(0, n - 1) + '…' : t)
const fmt = (n: number): string => (Number.isInteger(n) ? String(n) : n.toFixed(1))

export const plural = (n: number, word: string): string => `${n} ${word}${n === 1 ? '' : 's'}`

/** A project's own pale background, the same wherever it shows (plate, groups), so a glance says
 *  whose a row is. Orca offers tints, not colours: five that read as calm, red left for errors. */
const TINTS: NonNullable<BoxProps['background']>[] = ['accent', 'success', 'warning', 'muted', 'card']
export function tint(project: string): NonNullable<BoxProps['background']> {
  let h = 0
  for (const c of project) h = (h * 31 + c.charCodeAt(0)) >>> 0
  return TINTS[h % TINTS.length]
}

/** Groups in the order their first member appears. */
export function groupBy<T>(list: T[], key: (x: T) => string): [string, T[]][] {
  const m = new Map<string, T[]>()
  for (const x of list) m.set(key(x), [...(m.get(key(x)) ?? []), x])
  return [...m.entries()]
}

/** A metric now against its start, e.g. "31 ▼ 40". */
export function arrow(m: Metric): string {
  if (m.last === null) return `${m.key} ${fmt(m.baseline)} (start)`
  const d = m.last - m.baseline
  if (d === 0) return `${m.key} ${fmt(m.last)} = start`
  return `${fmt(m.last)} ${d > 0 ? '▲' : '▼'} ${fmt(m.baseline)}`
}

export function Section({ title, note }: { title: string; note?: string }) {
  return (
    <Row justify="between">
      <Text size="sm" weight="semibold">
        {title}
      </Text>
      {note ? (
        <Text size="xs" muted>
          {note}
        </Text>
      ) : null}
    </Row>
  )
}
