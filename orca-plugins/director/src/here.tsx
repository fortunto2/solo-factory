// Tab "Here": pinned sessions, the tab you are in (its topic), sessions in a scope.
import { Box, Button, Heading, IconButton, KeyValue, read, RelativeTime, Row, Select, set, Stack, Text } from 'orca'
import type { Here, Scope, Session } from './protocol'
import { here, linkTopic, openRuns, openSession, openTopic, pin, pins, scope, setScope, unpin } from './state'
import { clip, Section } from './ui'

function Pinned() {
  const list = read(pins)
  if (!list.length) return null
  return (
    <Stack gap="xs">
      <Section title="Pinned" />
      {list.map((p) => (
        <Row justify="between" gap="xs">
          <Button variant="ghost" size="sm" tooltip={p.title} onPress={() => openSession(p)}>
            {clip(p.title || p.sessionId.slice(0, 8), 38)}
          </Button>
          <Row gap="none">
            <Text size="xs" muted>{clip(p.where, 16)}</Text>
            <IconButton icon="close" label="Unpin" size="xs" variant="ghost" onPress={() => unpin(p.sessionId)} />
          </Row>
        </Row>
      ))}
    </Stack>
  )
}

function Card({ h }: { h: Here }) {
  const t = h.topic
  const where = [h.worktree, h.parent ? `from ${h.parent}` : ''].filter(Boolean).join(' · ')
  return (
    <Box border radius="md" padding="sm" direction="column" gap="xs">
      <Text size="xs" muted weight="semibold">YOU ARE HERE</Text>
      {t ? (
        <Stack gap="xs">
          <Heading level={3}>{t.title}</Heading>
          <Text size="xs" muted>{where}</Text>
          <KeyValue
            items={[
              ...(t.why ? [{ label: 'Why', value: clip(t.why, 160) }] : []),
              { label: 'Next', value: clip(t.next || '—', 200) },
              { label: 'Ball', value: t.ball === 'you' || t.ball === 'me' ? 'you' : t.ball || '—' }
            ]}
          />
          {t.links.length ? (
            <Row gap="xs" wrap>
              {t.links.map((l) => (
                <Button size="xs" variant="outline" tooltip={l.id} onPress={() => openTopic(l.id)}>{clip(l.title, 28)}</Button>
              ))}
            </Row>
          ) : null}
          <Row gap="xs">
            <Button size="xs" icon="terminal" onPress={() => openTopic(t.id)}>Open topic</Button>
          </Row>
        </Stack>
      ) : (
        <Stack gap="xs">
          <Heading level={3}>{h.worktree ?? 'No workspace focused'}</Heading>
          <Text size="xs" muted>No topic linked: this tab does not say why it exists.</Text>
          {h.path && h.topics.length ? (
            <Select
              label="Link to topic"
              placeholder="Link to topic…"
              options={h.topics.map((x) => ({ value: x.id, label: clip(x.title, 60) }))}
              onChange={(v) => void linkTopic(v)}
            />
          ) : null}
        </Stack>
      )}
    </Box>
  )
}

function SessionRow({ s }: { s: Session }) {
  return (
    <Row justify="between" gap="xs">
      <Button variant="ghost" size="sm" tooltip={s.title} onPress={() => openSession(s)}>
        {`${s.running ? '● ' : ''}${clip(s.title || s.sessionId.slice(0, 8), 34)}`}
      </Button>
      <Row gap="none">
        <RelativeTime at={s.updatedAt} format="short" muted />
        <IconButton icon="star" label="Pin" size="xs" variant="ghost" onPress={() => pin(s)} />
      </Row>
    </Row>
  )
}

/** All runs of one automation as one row: a press shows its newest run. */
function RunsRow({ name, list }: { name: string; list: Session[] }) {
  const open = read(openRuns) === name
  return (
    <Stack gap="none">
      <Row justify="between" gap="xs">
        <Button variant="ghost" size="sm" icon={open ? 'collapse' : 'expand'} onPress={() => set(openRuns, open ? null : name)}>
          {clip(name, 30)}
        </Button>
        <Text size="xs" muted>{`${list.length} run${list.length > 1 ? 's' : ''}`}</Text>
      </Row>
      {open ? list.map((s) => <SessionRow s={s} />) : null}
    </Stack>
  )
}

function Group({ list }: { list: Session[] }) {
  const runs = new Map<string, Session[]>()
  const plain: Session[] = []
  for (const s of list) {
    if (s.automation) runs.set(s.automation, [...(runs.get(s.automation) ?? []), s])
    else plain.push(s)
  }
  return (
    <Stack gap="none">
      {plain.map((s) => <SessionRow s={s} />)}
      {[...runs.entries()].map(([name, l]) => <RunsRow name={name} list={l} />)}
    </Stack>
  )
}

/** Sessions grouped by workspace, groups in the order of their newest session. */
function groups(list: Session[]): [string, Session[]][] {
  const m = new Map<string, Session[]>()
  for (const s of list) m.set(s.where, [...(m.get(s.where) ?? []), s])
  return [...m.entries()]
}

export function HereTab() {
  const h = read(here)
  const sc = read(scope)
  const scopes: Scope[] = ['Workspace', 'Project', 'All']
  return (
    <Stack gap="md">
      <Pinned />
      {h ? <Card h={h} /> : <Text size="sm" muted>Reading the focused tab…</Text>}
      {h?.error ? <Text size="xs" tone="danger">{h.error}</Text> : null}
      <Stack gap="xs">
        <Row justify="between">
          <Text size="sm" weight="semibold">Sessions</Text>
          <Row gap="none">
            {scopes.map((s) => (
              <Button size="xs" variant={s === sc ? 'outline' : 'ghost'} tone={s === sc ? 'accent' : 'neutral'} onPress={() => setScope(s)}>{s}</Button>
            ))}
          </Row>
        </Row>
        {groups(h?.sessions ?? []).map(([where, list]) => (
          <Stack gap="none">
            {sc === 'Workspace' ? null : <Text size="xs" muted weight="semibold">{where || 'no workspace'}</Text>}
            <Group list={list} />
          </Stack>
        ))}
      </Stack>
    </Stack>
  )
}
