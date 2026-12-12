// A markdown reader for the wiki (Rustam, 2026-12-12: Orca's own editor shows [[wikilinks]] but does
// not follow them). Reading is the default: rendered text, [[links]] open their page in a new tab,
// web links open in the browser. "Source" switches to plain text that edits and saves the file.

import type { EditorSession } from 'orca/frame'

type Doc = EditorSession<string>

const css = `
  body { margin: 0; font: 15px/1.6 -apple-system, system-ui, sans-serif; color: var(--orca-foreground); background: var(--orca-background); }
  .bar { position: sticky; top: 0; display: flex; gap: 8px; align-items: center; padding: 6px 16px; background: var(--orca-background);
         border-bottom: 1px solid color-mix(in srgb, var(--orca-foreground) 12%, transparent); font-size: 12px; z-index: 1; }
  .bar .meta { flex: 1; opacity: .6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .bar button { font: inherit; border: 1px solid color-mix(in srgb, var(--orca-foreground) 20%, transparent); background: none;
                color: inherit; border-radius: 6px; padding: 1px 8px; cursor: pointer; }
  main { max-width: 760px; margin: 0 auto; padding: 18px 24px 80px; }
  h1 { font-size: 1.7em; line-height: 1.25; margin: .4em 0 .5em; }
  h2 { font-size: 1.3em; margin: 1.4em 0 .4em; } h3 { font-size: 1.1em; margin: 1.2em 0 .3em; }
  p, ul, ol, blockquote, table, pre { margin: .6em 0; }
  a { color: #2f7de1; text-decoration: none; } a:hover { text-decoration: underline; }
  a.wiki { color: inherit; border-bottom: 1px dashed currentColor; cursor: pointer; }
  a.wiki.missing { opacity: .55; }
  code { font: .88em ui-monospace, monospace; background: color-mix(in srgb, var(--orca-foreground) 8%, transparent); padding: 1px 4px; border-radius: 4px; }
  pre { background: color-mix(in srgb, var(--orca-foreground) 6%, transparent); padding: 10px 12px; border-radius: 8px; overflow: auto; }
  pre code { background: none; padding: 0; }
  blockquote { border-left: 3px solid color-mix(in srgb, var(--orca-foreground) 25%, transparent); margin-left: 0; padding-left: 12px; opacity: .85; }
  table { border-collapse: collapse; font-size: .92em; } td, th { border: 1px solid color-mix(in srgb, var(--orca-foreground) 15%, transparent); padding: 4px 8px; }
  img { max-width: 100%; }
  .tags span { display: inline-block; font-size: 11px; padding: 0 6px; margin: 0 3px 3px 0; border-radius: 5px;
               background: color-mix(in srgb, var(--orca-foreground) 9%, transparent); }
  .lede { opacity: .7; margin-top: -.2em; }
  textarea { box-sizing: border-box; width: 100%; height: calc(100vh - 34px); border: 0; padding: 14px 18px; resize: none;
             font: 13px/1.5 ui-monospace, monospace; color: inherit; background: inherit; outline: none; }
`

const esc = (s: string): string => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c] as string)

/** The frontmatter as a few fields, and the body after it. */
function split(text: string): { meta: Record<string, string>; body: string } {
  const m = /^---\n([\s\S]*?)\n---\n?/.exec(text)
  if (!m) return { meta: {}, body: text }
  const meta: Record<string, string> = {}
  for (const line of m[1].split('\n')) {
    const k = /^([A-Za-z_]+):\s*(.*)$/.exec(line)
    if (k) meta[k[1]] = k[2].replace(/^["']|["']$/g, '')
  }
  return { meta, body: text.slice(m[0].length) }
}

/** Inline marks: code, wikilinks, links, images, bold, italic. Code spans are cut out first. */
function inline(src: string): string {
  const codes: string[] = []
  let s = src.replace(/`([^`]+)`/g, (_, c: string) => `\u0000${codes.push(esc(c)) - 1}\u0000`)
  s = esc(s)
  s = s.replace(/\[\[([^\]|#]+)(?:#[^\]|]*)?(?:\|([^\]]+))?\]\]/g, (_, name: string, label?: string) => {
    const n = name.trim()
    return `<a class="wiki" data-page="${esc(n)}">${label ? label : n}</a>`
  })
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g, (_, alt: string, url: string) =>
    /^https?:/.test(url) ? `<img alt="${alt}" src="${url}">` : `<em>[image: ${alt}]</em>`
  )
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, text: string, url: string) => {
    if (/^https?:/.test(url)) return `<a href="${url}" data-web>${text}</a>`
    const page = /([^/]+)\.md(?:#.*)?$/.exec(url)?.[1]
    return page ? `<a class="wiki" data-page="${page}">${text}</a>` : text
  })
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>').replace(/(^|[^*])\*([^*\n]+)\*/g, '$1<em>$2</em>')
  return s.replace(/\u0000(\d+)\u0000/g, (_, i: string) => `<code>${codes[Number(i)]}</code>`)
}

/** Blocks: headings, fences, quotes, lists, tables, paragraphs. Enough for the wiki, not CommonMark. */
function render(body: string): string {
  const out: string[] = []
  const lines = body.split('\n')
  for (let i = 0; i < lines.length; ) {
    const line = lines[i]
    if (/^```/.test(line)) {
      const code: string[] = []
      for (i++; i < lines.length && !/^```/.test(lines[i]); i++) code.push(lines[i])
      out.push(`<pre><code>${esc(code.join('\n'))}</code></pre>`)
      i++
      continue
    }
    const h = /^(#{1,6})\s+(.*)$/.exec(line)
    if (h) {
      out.push(`<h${h[1].length}>${inline(h[2])}</h${h[1].length}>`)
      i++
      continue
    }
    if (/^>\s?/.test(line)) {
      const q: string[] = []
      for (; i < lines.length && /^>\s?/.test(lines[i]); i++) q.push(lines[i].replace(/^>\s?/, ''))
      out.push(`<blockquote>${render(q.join('\n'))}</blockquote>`)
      continue
    }
    if (/^\s*([-*+]|\d+[.)])\s+/.test(line)) {
      const ordered = /^\s*\d/.test(line)
      const items: string[] = []
      for (; i < lines.length && /^\s*([-*+]|\d+[.)])\s+|^\s{2,}\S/.test(lines[i]); i++) {
        if (/^\s*([-*+]|\d+[.)])\s+/.test(lines[i])) items.push(lines[i].replace(/^\s*([-*+]|\d+[.)])\s+/, ''))
        else items[items.length - 1] += ' ' + lines[i].trim()
      }
      const tag = ordered ? 'ol' : 'ul'
      out.push(
        `<${tag}>${items.map((x) => `<li>${inline(x.replace(/^\[( |x)\]\s*/, (_, c: string) => (c === 'x' ? '☑ ' : '☐ ')))}</li>`).join('')}</${tag}>`
      )
      continue
    }
    if (/^\|.*\|\s*$/.test(line) && /^\|?\s*:?-{2,}/.test(lines[i + 1] ?? '')) {
      const row = (l: string) =>
        l
          .trim()
          .replace(/^\||\|$/g, '')
          .split('|')
          .map((c) => c.trim())
      const head = row(line)
      const rows: string[][] = []
      for (i += 2; i < lines.length && /^\|/.test(lines[i]); i++) rows.push(row(lines[i]))
      out.push(
        `<table><tr>${head.map((c) => `<th>${inline(c)}</th>`).join('')}</tr>${rows.map((r) => `<tr>${r.map((c) => `<td>${inline(c)}</td>`).join('')}</tr>`).join('')}</table>`
      )
      continue
    }
    if (!line.trim()) {
      i++
      continue
    }
    const para: string[] = []
    for (; i < lines.length && lines[i].trim() && !/^(#{1,6}\s|```|>|\s*([-*+]|\d+[.)])\s|\|)/.test(lines[i]); i++) para.push(lines[i])
    if (!para.length) para.push(lines[i++])
    out.push(`<p>${inline(para.join(' '))}</p>`)
  }
  return out.join('\n')
}

const style = document.createElement('style')
style.textContent = css
document.head.append(style)
const bar = document.createElement('div')
bar.className = 'bar'
const view = document.createElement('div')
document.body.append(bar, view)

const doc: Doc = await orca.document!.session<string>({})
let source = false

function draw(): void {
  const { meta, body } = split(doc.value)
  const tags = (meta.tags ?? '')
    .replace(/^\[|\]$/g, '')
    .split(',')
    .map((t) => t.trim())
    .filter(Boolean)
  bar.innerHTML =
    `<span class="meta">${esc([meta.type, meta.created && `created ${meta.created}`, meta.updated && `updated ${meta.updated}`].filter(Boolean).join(' · '))}</span>` +
    `<button data-act="source">${source ? 'Read' : 'Source'}</button>`
  if (source) {
    view.innerHTML = '<textarea spellcheck="false"></textarea>'
    const t = view.querySelector('textarea') as HTMLTextAreaElement
    t.value = doc.value
    t.readOnly = doc.readOnly
    t.addEventListener('input', () => doc.change(t.value))
    return
  }
  // The page's own '# heading' leads when it has one, else the frontmatter title; the lede and tags follow it.
  const h1 = /^\s*#\s+(.*)\n?/.exec(body)
  const title = h1 ? h1[1] : meta.title
  const rest = h1 ? body.slice(h1[0].length) : body
  view.innerHTML =
    `<main>` +
    (title ? `<h1>${inline(title)}</h1>` : '') +
    (meta.description ? `<p class="lede">${inline(meta.description)}</p>` : '') +
    (tags.length ? `<div class="tags">${tags.map((t) => `<span>#${esc(t)}</span>`).join('')}</div>` : '') +
    render(rest) +
    `</main>`
}

bar.addEventListener('click', (e) => {
  if ((e.target as HTMLElement).dataset.act === 'source') {
    source = !source
    draw()
  }
})
view.addEventListener('click', (e) => {
  const a = (e.target as HTMLElement).closest('a') as HTMLAnchorElement | null
  if (!a) return
  e.preventDefault()
  if (a.dataset.page) {
    void orca.plugin.request('wiki.open', { name: a.dataset.page }).then((r) => {
      if (r && !r.ok) a.classList.add('missing')
    })
  } else if (a.dataset.web !== undefined) void orca.shell?.openExternal(a.href)
})
doc.onReplace(() => !source && draw())
draw()
