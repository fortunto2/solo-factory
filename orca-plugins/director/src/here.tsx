// Tab "Here": pinned sessions, the task behind the focused tab (when there is one), and the sessions
// of a scope, one framed group per workspace. Colour says what a session is doing.
import {
  Badge,
  Box,
  Button,
  Heading,
  IconButton,
  KeyValue,
  List,
  ListItem,
  read,
  RelativeTime,
  Row,
  set,
  Stack,
  Text,
  type OrcaNode,
  type Tone
} from 'orca'
import type { Here, Pin, Scope, Session } from './protocol'
import { here, openRuns, openSession, openTopic, pin, pins, scope, setScope, unpin } from './state'
import { clip, groupBy, plural, Section, dot } from './ui'

/** What an open tab's agent is doing, as a word: the colour alone took a second look. Finished: nothing. */
const STATE: Record<NonNullable<Session['state']>, [Tone, string] | null> = {
  working: ['accent', 'working'],
  blocked: ['warning', 'your move'],
  waiting: ['warning', 'your move'],
  done: null
}

/** One session: the whole row is the press target (shows its tab, or resumes it), with its state
 *  word and `info` inside; `action` (pin, unpin) sits outside it, as a row may hold no control. */
function SessionLine({ s, label, info, action }: { s: Pin | Session; label: string; info: OrcaNode; action: OrcaNode }) {
  const mark = 'state' in s && s.state ? STATE[s.state] : null
  return (
    <Row gap="none" align="center">
      <Box grow minWidth={0}>
        <List>
          <ListItem title={clip(label || s.sessionId.slice(0, 8), 40)} onPress={() => openSession(s)}>
            <Row gap="xs" align="center">
              {mark ? <Badge tone={mark[0]}>{mark[1]}</Badge> : null}
              {info}
            </Row>
          </ListItem>
        </List>
      </Box>
      {action}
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
          info={
            <Text size="xs" muted>
              {p.where}
            </Text>
          }
          action={<IconButton icon="close" label="Unpin" size="xs" variant="ghost" onPress={() => unpin(p.sessionId)} />}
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
      label={s.title}
      info={<RelativeTime at={s.updatedAt} format="short" muted />}
      action={<IconButton icon="star" label="Pin" size="xs" variant="ghost" onPress={() => pin(s)} />}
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
function Group({ where, list, current, above, home }: { where: string; list: Session[]; current: boolean; above: boolean; home: string }) {
  // The focused project is named once, at the top: its worktrees are named by themselves here.
  const [p, wt] = where.split(' · ')
  const [project, worktree] = p === home && wt ? [wt, ''] : [p, wt]
  return (
    <Box border={current ? 'accent' : true} radius="sm" padding="xs" direction="column" gap="none">
      <Row justify="between" gap="xs">
        <Row gap="xs">
          <Text size="sm" weight="semibold">
            {project ? `${dot(p)} ${project}` : 'no workspace'}
          </Text>
          {worktree ? (
            <Text size="sm" muted truncate>
              {worktree}
            </Text>
          ) : null}
        </Row>
        {current ? <Badge>you are here</Badge> : above ? <Badge>folder above</Badge> : null}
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

export function HereTab() {
  const h = read(here)
  const sc = read(scope)
  const scopes: Scope[] = ['Workspace', 'Project', 'All']
  return (
    <Stack gap="md">
      <Pinned />
      {h ? (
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
        {groupBy(h?.sessions ?? [], (s) => s.where).map(([where, list]) => (
          <Group
            where={where}
            list={list}
            current={list.some((s) => s.workspaceId === h?.workspaceId)}
            above={list.some((s) => h?.above?.includes(s.workspaceId ?? ''))}
            home={sc === 'All' ? '' : (h?.where?.split(' · ')[0] ?? '')} // All: every name in full, the same wherever you are
          />
        ))}
      </Stack>
    </Stack>
  )
}
