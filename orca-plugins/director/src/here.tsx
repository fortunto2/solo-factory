// Tab "Here": the sessions of a scope as one tree (pinned first, then one branch per workspace, an
// automation's runs folded under it), then the task behind the focused tab when there is one.
// Arrow keys walk the tree; resting on a chat opens it, so nothing needs Enter (Space stays free).
import { atom, Box, Button, Heading, KeyValue, read, Row, set, Stack, Text, Tree, update, type TreeItem } from 'orca'
import type { Here, Pin, Scope, Session } from './protocol'
import { here, openSession, openTopic, pin, pins, scope, setScope, unpin } from './state'
import { clip, dot, groupBy } from './ui'

/** What an open tab's agent is doing, as a sign before its title. Finished: none. */
const MARK: Record<NonNullable<Session['state']>, string> = { working: '⚡ ', blocked: '✋ ', waiting: '✋ ', done: '' }

const ago = (at: number): string => {
  const m = Math.round((Date.now() - at) / 60_000)
  return m < 1 ? 'now' : m < 60 ? `${m}m` : m < 1440 ? `${Math.round(m / 60)}h` : `${Math.round(m / 1440)}d`
}

/** Branches folded or unfolded by hand, against the default (workspaces open, runs folded). */
const toggled = atom<string[]>('toggled', [], { persist: 'plugin' })
const picked = atom<string | null>(null)
const REST_MS = 300 // a pause on a row opens it; quick arrow presses pass over rows
let resting: ReturnType<typeof setTimeout> | undefined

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

/** A fixed order, so nothing moves under the pointer: groups by name, sessions newest-started first.
 *  Activity order reshuffled the list on every press (a focused chat counts as active). */
const steady = (list: Session[]): Session[] =>
  [...list].sort(
    (a, b) => a.where.localeCompare(b.where) || (b.createdAt ?? 0) - (a.createdAt ?? 0) || a.sessionId.localeCompare(b.sessionId)
  )

const chat = (s: Session): TreeItem => ({
  key: `s:${s.sessionId}`,
  label: `${s.state ? MARK[s.state] : ''}${clip(s.title || s.sessionId.slice(0, 8), 36)}`,
  description: ago(s.updatedAt)
})

/** The tree and, by key, what each row opens. */
function build(h: Here | null, list: Pin[], home: string): { items: TreeItem[]; open: Map<string, Pin | Session> } {
  const open = new Map<string, Pin | Session>()
  const items: TreeItem[] = []
  if (list.length)
    items.push({
      key: 'pinned',
      label: '📌 Pinned',
      children: list.map((p) => {
        open.set(`p:${p.sessionId}`, p)
        return { key: `p:${p.sessionId}`, label: clip(p.title, 36), description: p.where }
      })
    })
  for (const [where, group] of groupBy(steady(h?.sessions ?? []), (s) => s.where)) {
    for (const s of group) open.set(`s:${s.sessionId}`, s)
    // The focused project is named once, on the plate: its worktrees are named by themselves here.
    const [p, wt] = where.split(' · ')
    const name = p === home && wt ? wt : where
    const current = group.some((s) => s.workspaceId === h?.workspaceId)
    const above = group.some((s) => h?.above?.includes(s.workspaceId ?? ''))
    items.push({
      key: `g:${where}`,
      label: where ? `${dot(p)} ${name}` : 'no workspace',
      description: current ? 'you are here' : above ? 'folder above' : undefined,
      children: [
        ...group.filter((s) => !s.automation).map(chat),
        ...groupBy(
          group.filter((s) => s.automation),
          (s) => s.automation!
        ).map(([auto, runs]) => ({
          key: `r:${where}:${auto}`,
          label: auto,
          description: `${runs.length} run${runs.length === 1 ? '' : 's'}`,
          children: runs.map(chat)
        }))
      ]
    })
  }
  return { items, open }
}

const branches = (items: readonly TreeItem[]): string[] => items.flatMap((i) => (i.children ? [i.key, ...branches(i.children)] : []))

export function HereTab() {
  const h = read(here)
  const sc = read(scope)
  const scopes: Scope[] = ['Workspace', 'Project', 'All']
  const list = read(pins)
  const { items, open } = build(h, list, sc === 'All' ? '' : (h?.where?.split(' · ')[0] ?? ''))
  const flip = new Set(read(toggled))
  const expanded = branches(items).filter((k) => k.startsWith('r:') === flip.has(k))
  const key = read(picked)
  const chosen = key ? open.get(key) : undefined
  const isPinned = !!chosen && list.some((p) => p.sessionId === chosen.sessionId)
  const go = (k: string) => {
    const s = open.get(k)
    if (s) openSession({ ...s, terminalId: 'terminalId' in s ? s.terminalId : undefined })
  }
  return (
    <Stack gap="md">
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
        <Tree
          label="Sessions"
          items={items}
          selected={key ?? undefined}
          expanded={expanded}
          onToggle={({ key: k }) => update(toggled, (t) => (t.includes(k) ? t.filter((x) => x !== k) : [...t, k]))}
          onSelect={({ key: k }) => {
            set(picked, k)
            clearTimeout(resting)
            if (open.has(k)) resting = setTimeout(() => go(k), REST_MS)
          }}
          onAction={({ key: k }) => {
            clearTimeout(resting)
            go(k)
          }}
        />
        <Row gap="xs" align="center">
          <Text size="xs" muted>
            ⚡ working · ✋ your move · ↑↓ walk
          </Text>
          <Button
            size="xs"
            variant="ghost"
            icon={isPinned ? 'close' : 'star'}
            disabled={!chosen || (!isPinned && !('updatedAt' in chosen))}
            onPress={() => chosen && (isPinned ? unpin(chosen.sessionId) : 'updatedAt' in chosen && pin(chosen))}
          >
            {isPinned ? 'Unpin' : 'Pin'}
          </Button>
        </Row>
      </Stack>
      {h?.error ? (
        <Text size="xs" tone="danger">
          {h.error}
        </Text>
      ) : null}
      {h ? <Task h={h} /> : null}
    </Stack>
  )
}
