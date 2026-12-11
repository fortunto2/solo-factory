// Tab "Here": pinned sessions, the tab you are in (its topic), sessions in a scope.
import { Box, Button, Heading, IconButton, KeyValue, read, RelativeTime, Row, Select, set, Spinner, Stack, Text, type OrcaNode } from 'orca'
import type { Here, Pin, Scope, Session } from './protocol'
import { going, here, linkTopic, openRuns, openSession, openTopic, pin, pins, scope, setScope, unpin } from './state'
import { clip, groupBy, plural, Section } from './ui'

/** One session: a press shows it; `end` is what sits on the right. */
function SessionLine({ s, label, end }: { s: Pin | Session; label: string; end: OrcaNode }) {
  return (
    <Row justify="between" gap="xs">
      <Button variant="ghost" size="sm" tooltip={s.title} disabled={read(going) !== null} onPress={() => openSession(s)}>
        {clip(label || s.sessionId.slice(0, 8), 36)}
      </Button>
      <Box direction="row" align="center" shrink={false}>{end}</Box>
    </Row>
  )
}

function Pinned() {
  const list = read(pins)
  if (!list.length) return null
  return (
    <Stack gap="xs">
      <Section title="Pinned" />
      {list.map((p) => (
        <SessionLine
          s={p}
          label={p.title}
          end={
            <>
              <Text size="xs" muted truncate>{p.where}</Text>
              <IconButton icon="close" label="Unpin" size="xs" variant="ghost" onPress={() => unpin(p.sessionId)} />
            </>
          }
        />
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
              { label: 'Ball', value: t.ball || '—' }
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
    <SessionLine
      s={s}
      label={s.title && `${s.running ? '● ' : ''}${s.title}`}
      end={
        <>
          <RelativeTime at={s.updatedAt} format="short" muted />
          <IconButton icon="star" label="Pin" size="xs" variant="ghost" onPress={() => pin(s)} />
        </>
      }
    />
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
        <Text size="xs" muted>{plural(list.length, 'run')}</Text>
      </Row>
      {open ? list.map((s) => <SessionRow s={s} />) : null}
    </Stack>
  )
}

/** A workspace's sessions: plain ones, then one folded row per automation. */
function Group({ list }: { list: Session[] }) {
  return (
    <Stack gap="none">
      {list.filter((s) => !s.automation).map((s) => <SessionRow s={s} />)}
      {groupBy(list.filter((s) => s.automation), (s) => s.automation!).map(([name, l]) => <RunsRow name={name} list={l} />)}
    </Stack>
  )
}

/** While a switch loads: what is shown belongs to the tab you left, so it goes grey and says so. */
function Switching({ to, h }: { to: string; h: Here | null }) {
  return (
    <Box border radius="md" padding="sm" direction="column" gap="xs">
      <Row gap="xs">
        <Spinner label="Loading" labelHidden />
        <Text size="sm" weight="semibold">{`Opening ${to}…`}</Text>
      </Row>
      {h ? <Text size="xs" muted>{`Was: ${h.topic?.title ?? h.worktree ?? ''}`}</Text> : null}
    </Box>
  )
}

export function HereTab() {
  const h = read(here)
  const sc = read(scope)
  const to = read(going)
  const scopes: Scope[] = ['Workspace', 'Project', 'All']
  return (
    <Stack gap="md">
      <Pinned />
      {to !== null ? <Switching to={to} h={h} /> : h ? <Card h={h} /> : <Text size="sm" muted>Reading the focused tab…</Text>}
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
        {groupBy(h?.sessions ?? [], (s) => s.where).map(([where, list]) => (
          <Stack gap="none">
            {sc === 'Workspace' ? null : <Text size="xs" muted weight="semibold">{where || 'no workspace'}</Text>}
            <Group list={list} />
          </Stack>
        ))}
      </Stack>
    </Stack>
  )
}
