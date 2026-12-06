# Motion and page modes

Read in step 3 (visual system), with `layout-type-spacing.md`. Two decisions: what mode a page is in
(it sets how much the design may show off), and how anything on it moves.

Sources, rewritten as rules: Emil Kowalski's design-engineering skills (github.com/emilkowalski/skills,
MIT), Apple's *Designing Fluid Interfaces* (WWDC 2018) as those skills translate it for the web, and
the page-mode frame of pbakaus/impeccable (Apache-2.0). Their full skills install from skills.sh when a
project needs gesture or spring work in depth.

## Page modes

| Mode | The visitor | Pages | Allowed |
|---|---|---|---|
| Persuade | decides and acts | home, pricing, launch, campaign | real imagery and video, brand gradients, slower film-like motion |
| Operate | does a task | tools, dashboards, editors, settings | density, one primary action, almost no motion |
| Read | understands | docs, guides, blog, legal | type and measure first, no decoration |
| Experience | is inside the work | showcase, portfolio, a home built as a film | the work fills the screen, the interface recedes |

A site keeps one header and footer across modes; the mode changes what sits between them. A cinematic
home never makes the tool pages cinematic.

## Motion tokens

Three curves and five durations in the tokens block, nothing typed inline:

```css
--ease-out: cubic-bezier(0.23, 1, 0.32, 1);     /* entering; the default */
--ease-in-out: cubic-bezier(0.77, 0, 0.175, 1); /* moving on screen */
--ease-drawer: cubic-bezier(0.32, 0.72, 0, 1);  /* sheets, drawers (iOS-like) */
--duration-press: 140ms;  --duration-small: 180ms;  --duration-menu: 220ms;
--duration-panel: 320ms;  --duration-film: 700ms;  /* a whole screen changing, never a control */
```

## Rules

1. **Decide whether it moves at all.** Used hundreds of times a day (keyboard actions, a tool's main
   button): no animation. Tens of times (hover, list navigation): barely. Occasional (modal, drawer,
   toast): standard. Rare (first visit, a finished result): may delight.
2. **Name the reason**: spatial (where it came from), state (what changed), feedback (what the user
   did), explanation (marketing). "It looks nice" is a reason only in Persuade and Experience.
3. **Never `ease-in` on UI**: it starts slow and the interface feels late. Built-in CSS curves are too
   weak; use the tokens.
4. **UI stays under 300ms**; modals and drawers up to ~500ms; only full-screen transitions are slower.
5. **Feedback on press, not on release**: `:active { transform: scale(0.97) }`.
6. **Nothing appears from nothing**: enter from `scale(0.95)` + `opacity: 0`, not `scale(0)`. Exit the
   way it entered, faster. Popovers scale from their trigger; modals stay centred.
7. **Animate `transform` and `opacity` only**, name the properties (never `transition: all`), add
   `will-change` only to fix a measured jank.
8. **Interruptible**: anything the user can grab or reverse (drag, sheet, carousel) runs on springs that
   start from the current on-screen value, not on CSS keyframes. Default spring: no bounce; bounce only
   when the gesture itself carried momentum (a flick).
9. **Skip enter animations on page load**; stagger a group's entrance by 30-60ms per item, not more.
10. **Reduced motion keeps meaning**: under `prefers-reduced-motion: reduce`, slides, scale and parallax
    become cross-fades or nothing; colour changes stay; a background video becomes a still. Avoid
    full-viewport moving backgrounds without that switch.

## Small details that read as quality

- Concentric radii: inner radius = outer radius − padding.
- Shadows for elevation (things that float), borders for structure; not both on one card.
- `font-variant-numeric: tabular-nums` on any number that changes (timers, prices, counters).
- `text-wrap: balance` on headings, `pretty` on body.
- Hit area at least 44×44 even when the icon is 16px.
- Icon stroke matches the text weight beside it.

## Grep gate additions

```bash
grep -nE "transition(-property)?:\s*all|(transition|animation)[^;]*\bease-in\b[^-]|scale\(0\)" src/ -r
```
