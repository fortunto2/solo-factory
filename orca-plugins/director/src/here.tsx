// Tab "Here": pinned sessions, the task behind the focused tab (when there is one), and the sessions
// of a scope, one framed group per workspace. Colour says what a session is doing.
import {
  Badge,
  Box,
  Button,
  Heading,
  IconButton,
  KeyValue,
  read,
  RelativeTime,
  Row,
  set,
  Spinner,
  Stack,
  Text,
  type OrcaNode,
  type Tone
} from 'orca'
import type { Here, Pin, Scope, Session } from './protocol'
import { going, here, openRuns, openSession, openTopic, pin, pins, scope, setScope, unpin } from './state'
import { clip, groupBy, plural, Section } from './ui'

/** An open tab's state as a colour: working is blue, waiting on you is yellow, idle is plain. */
const TONE: Record<NonNullable<Session['state']>, Tone> = {
  working: 'accent',
  blocked: 'warning',
  waiting: 'warning',
  done: 'neutral'
}

/** One session: a press shows its tab (or resumes it); `end` is what sits on the right. */
function SessionLine({ s, label, end }: { s: Pin | Session; label: string; end: OrcaNode }) {
  const state = 'state' in s ? s.state : undefined
  return (
    <Row justify="between" gap="xs">
      <Button
        variant="ghost"
        size="sm"
        tone={state ? TONE[state] : 'neutral'}
        tooltip={s.title}
        disabled={read(going) !== null}
        onPress={() => openSession(s)}
      >
        {clip(label || s.sessionId.slice(0, 8), 36)}
      </Button>
      <Box direction="row" align="center" shrink={false}>
        {end}
      </Box>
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
              <Text size="xs" muted truncate>
                {p.where}
              </Text>
              <IconButton icon="close" label="Unpin" size="xs" variant="ghost" onPress={() => unpin(p.sessionId)} />
            </>
          }
        />
      ))}
    </Stack>
  )
}

/** The task this tab works on, when the harness knows one; nothing otherwise. */
function Task({ h }: { h: Here }) {
  const t = h.topic
  if (!t) return null
  return (
    <Box border="accent" radius="md" padding="sm" direction="column" gap="xs">
      <Text size="xs" muted weight="semibold">
        THIS TAB WORKS ON
      </Text>
      <Heading level={3}>{t.title}</Heading>
      <KeyValue
        items={[
          { label: 'Next', value: clip(t.next || '—', 200) },
          { label: 'Whose move', value: t.ball || '—' }
        ]}
      />
      <Row gap="xs" wrap>
        <Button size="xs" icon="terminal" onPress={() => openTopic(t.id)}>
          Details
        </Button>
        {t.links.map((l) => (
          <Button size="xs" variant="ghost" tooltip={l.id} onPress={() => openTopic(l.id)}>
            {clip(l.title, 28)}
          </Button>
        ))}
      </Row>
    </Box>
  )
}

function SessionRow({ s }: { s: Session }) {
  return (
    <SessionLine
      s={s}
      label={s.title && `${s.terminalId ? '● ' : ''}${s.title}`}
      end={
        <>
          <RelativeTime at={s.updatedAt} format="short" muted />
          <IconButton icon="star" label="Pin" size="xs" variant="ghost" onPress={() => pin(s)} />
        </>
      }
    />
  )
}

/** All runs of one automation as one row: a press shows them. */
function RunsRow({ name, list }: { name: string; list: Session[] }) {
  const open = read(openRuns) === name
  return (
    <Stack gap="none">
      <Row justify="between" gap="xs">
        <Button variant="ghost" size="sm" icon={open ? 'collapse' : 'expand'} onPress={() => set(openRuns, open ? null : name)}>
          {clip(name, 30)}
        </Button>
        <Text size="xs" muted>
          {plural(list.length, 'run')}
        </Text>
      </Row>
      {open ? list.map((s) => <SessionRow s={s} />) : null}
    </Stack>
  )
}

/** One workspace: a frame, its name, its sessions, then one folded row per automation. */
function Group({ where, list, current }: { where: string; list: Session[]; current: boolean }) {
  return (
    <Box border={current ? 'accent' : true} radius="sm" padding="xs" direction="column" gap="none">
      <Row justify="between" gap="xs">
        <Row gap="xs">
          <Text size="sm" weight="semibold">
            {where || 'no workspace'}
          </Text>
          {current ? <Badge tone="accent">you are here</Badge> : null}
        </Row>
        <Text size="xs" muted>
          {plural(list.length, 'session')}
        </Text>
      </Row>
      {list
        .filter((s) => !s.automation)
        .map((s) => (
          <SessionRow s={s} />
        ))}
      {groupBy(
        list.filter((s) => s.automation),
        (s) => s.automation!
      ).map(([name, l]) => (
        <RunsRow name={name} list={l} />
      ))}
    </Box>
  )
}

/** While a switch loads: what is shown belongs to the tab you left, so it says where it is going. */
function Switching({ to, h }: { to: string; h: Here | null }) {
  return (
    <Box border radius="md" padding="sm" direction="column" gap="xs">
      <Row gap="xs">
        <Spinner label="Loading" labelHidden />
        <Text size="sm" weight="semibold">{`Opening ${to}…`}</Text>
      </Row>
      {h ? <Text size="xs" muted>{`Was: ${h.worktree ?? ''}`}</Text> : null}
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
      {to !== null ? (
        <Switching to={to} h={h} />
      ) : h ? (
        <Task h={h} />
      ) : (
        <Text size="sm" muted>
          Reading the focused tab…
        </Text>
      )}
      {h?.error ? (
        <Text size="xs" tone="danger">
          {h.error}
        </Text>
      ) : null}
      <Stack gap="xs">
        <Row justify="between">
          <Text size="sm" weight="semibold">
            Sessions
          </Text>
          <Row gap="none">
            {scopes.map((s) => (
              <Button size="xs" variant={s === sc ? 'outline' : 'ghost'} tone={s === sc ? 'accent' : 'neutral'} onPress={() => setScope(s)}>
                {s}
              </Button>
            ))}
          </Row>
        </Row>
        <Row gap="xs" wrap>
          <Text size="xs" muted>
            ● open tab:
          </Text>
          <Badge tone="accent">working</Badge>
          <Badge tone="warning">waits for you</Badge>
          <Text size="xs" muted>
            plain: idle or closed
          </Text>
        </Row>
        {groupBy(h?.sessions ?? [], (s) => s.where).map(([where, list]) => (
          <Group where={where} list={list} current={list.some((s) => s.workspaceId === h?.workspaceId)} />
        ))}
      </Stack>
    </Stack>
  )
}
