# Reference styles and build styles

Pick one visual style and one build style before writing the first scene; mixing styles inside
one film reads as unfinished. Values are starting points, not rules. Durations are in seconds,
easings are GSAP names.

## Visual styles

### 1. Dark data explainer
- **Palette:** near-black `#0b0d12` ground, white text, one alarm accent (red `#ff4d3d`), one
  highlight (amber `#ffd34d`), one "system" color (blue `#7cb4ff`), green `#3ccf7a` only for
  "passes/OK".
- **Type:** Inter 600-800 for numbers and headlines, JetBrains Mono for labels, code, URLs.
  Numbers huge (160-220 px), labels small caps with letter spacing.
- **Motion:** `back.out(1.6-2.2)` pops at 0.22-0.4 s, `power2/3.out` slides at 0.3-0.6 s,
  counters `power1/2.out` over 1.4-2.4 s, yoyo pulses (scale 1.08-1.12, 0.15-0.25 s) on the
  spoken number.
- **Transitions:** white flash (opacity 0.85 → 0 in 0.16 s) on hard cuts; crossfade 0.3 s between
  scenes.
- **Sound:** synthesized pops, whooshes, ticks; quiet electronic bed ducked under voice.
- **Use for:** research results, security findings, "the number is the story" pieces.

### 2. Kinetic typography
- **Palette:** two colors at full contrast (black/white or a brand color and white), one swap
  per section.
- **Type:** one heavy grotesk (900 weight), words at 120-300 px, tight leading.
- **Motion:** each word enters on its spoken timestamp; `expo.out` 0.25-0.35 s; scale-from 1.6;
  occasional rotation 5-15°; stagger 0.04-0.08 s per letter for emphasis words only.
- **Transitions:** the last word of a line becomes the first shape of the next (scale up to fill).
- **Sound:** music-led, cut to the beat; few effects, the type is the rhythm.
- **Use for:** quotes, manifestos, short social clips without footage.

### 3. Terminal / developer
- **Palette:** `#0d1117` background, `#c9d1d9` text, green prompt `#3fb950`, blue paths `#58a6ff`,
  yellow warnings.
- **Type:** monospace only (JetBrains Mono, IBM Plex Mono) 28-40 px.
- **Motion:** typing with `ease: "steps(N)"` on a width or clip reveal (N = characters), cursor
  blink 0.5 s, output lines appear whole with 0.1-0.25 s fade; scroll by `y`.
- **Transitions:** clear-screen cut; window slides in from the bottom 0.4 s.
- **Sound:** key clicks per step, a soft enter thud, a chime on success.
- **Use for:** CLI tools, agent workflows, "how to fix it" endings.

### 4. Editorial paper
- **Palette:** off-white `#f6f2ea`, ink `#1a1a1a`, one red pencil accent, grey rules.
- **Type:** serif headlines (Source Serif, Fraunces), sans for captions; column widths ≤ 70 ch.
- **Motion:** slow and quiet: `power1.inOut` 0.8-1.2 s, underline draws (`scaleX` from 0),
  highlighter sweeps behind words, footnote markers popping in.
- **Transitions:** page turn or slide left 0.8 s; paper grain overlay stays.
- **Sound:** soft piano or strings; paper rustle on transitions; pencil scratch for strikes.
- **Use for:** essays, paper summaries, long-form explanations for a general audience.

### 5. Playful isometric
- **Palette:** saturated pastels on a light ground, soft shadows, rounded corners (24-40 px).
- **Type:** rounded sans (Nunito, Poppins) 600-800.
- **Motion:** objects drop in with `bounce.out` or `back.out(2.5)` 0.4-0.6 s, blocks stack one by
  one (stagger 0.08-0.12 s), squash and stretch on landing (scaleY 0.85 → 1).
- **Transitions:** camera pans across one big isometric scene (`x`/`y` on a world container).
- **Sound:** pops pitched up as blocks stack, boing on landings, light ukulele or marimba bed.
- **Use for:** onboarding, consumer apps, explaining a flow to non-experts.

### 6. Documentary, screenshot-led
- **Palette:** whatever the screenshots are; frame them on dark grey with a 1-2 px border and a
  drop shadow; one marker color for circles and arrows.
- **Type:** neutral sans for lower thirds; quotes from the screenshot re-set large.
- **Motion:** Ken Burns on every still (scale 1.0 → 1.08 over the shot, slight `x` drift), hand-drawn
  circle around the key line (stroke-dashoffset), zoom into the detail 0.6-0.8 s `power2.inOut`.
- **Transitions:** hard cuts on the beat; a flash for the reveal.
- **Sound:** low drone, typewriter for quotes, camera-shutter for each new document.
- **Use for:** evidence, timelines, investigations, "we checked our own domains" segments.

### 7. Product launch gradient
- **Palette:** deep gradient (violet → blue or orange → pink), glassy cards (white 8-12 %
  opacity, blur), bright white type.
- **Type:** display sans 700-800, product name huge, feature lines short.
- **Motion:** cards float in with `power3.out` 0.6 s and parallax (`y` at different speeds),
  light sweeps across cards, UI mockups slide up from the bottom.
- **Transitions:** gradient shifts hue between sections; zoom-through into the next card.
- **Sound:** uplifting electronic track, riser before the reveal, impact on the logo.
- **Use for:** launches, app-store previews, feature announcements.

### 8. Minimal Swiss grid
- **Palette:** white, black, one primary (red `#e30613` or blue `#0057ff`).
- **Type:** Helvetica/Inter, flush left, strict 12-column grid, big numerals.
- **Motion:** elements move along grid lines only; `power4.inOut` 0.5-0.7 s; masks reveal
  left-to-right; nothing rotates.
- **Transitions:** blocks of color wipe the frame on grid boundaries.
- **Sound:** minimal: clicks on grid moves, sparse piano or none.
- **Use for:** data summaries for design-literate audiences, annual reports, conference openers.

### 9. Retro CRT / synthwave
- **Palette:** black, magenta `#ff2bd6`, cyan `#00f0ff`, sun gradient orange-pink.
- **Type:** wide display face or pixel font; glow via text-shadow.
- **Motion:** scanline overlay, chromatic offset (two copies shifted 2-4 px), glitch jumps (`steps`),
  grid floor scrolling (`y` loop).
- **Transitions:** CRT power-off (scaleY to 0.01 then scaleX to 0), static noise cut.
- **Sound:** analog synth arps, tape stop on transitions.
- **Use for:** games, music, nostalgic or hacker-flavored pieces.

### 10. Hand-drawn whiteboard
- **Palette:** white board, marker black/blue/red, sticky-note yellow.
- **Type:** handwriting face (Caveat, Patrick Hand) for labels, clean sans for numbers.
- **Motion:** SVG strokes drawn with stroke-dashoffset 0.6-1.5 s, arrows draw then pop the head,
  sticky notes slap on with a small rotation.
- **Transitions:** erase wipe, or pan to an empty part of the board.
- **Sound:** marker squeak per stroke, paper slap for notes.
- **Use for:** processes, architecture, teaching.

## Build styles (how the film is assembled)

### Voice-first (default for explainers)
Write the script, voice each scene, speed and concatenate, write `plan.json`; place every tween
at `A(scene, word_time)`; captions from whisper timings; music and effects generated from the
same plan. Picture never sets the length. See [lessons.md](lessons.md).

### Music-first (cut to the beat)
Pick or generate the track, detect beats (librosa `beat_track` or a known BPM and offset), write
`beats.json`; every cut and pop lands on a beat or a bar; text is short so it reads within 2-4
beats. Voice, if any, is placed after and the music ducks under it.

### Screenshot montage
Gather real stills first (each one a source you can cite), order them as an argument, give each
0.4-3 s with Ken Burns, flashes or hard cuts on beats, overlay one number or quote per still.
Fast in the hook (≈ 0.4 s), slower in the body (2-3 s).

### Single canvas, continuous camera
One large world (an SVG or a big DOM container, or one canvas) holding every scene side by side;
the "camera" is a tween on the world's `x`/`y`/`scale`. No cuts: the viewer travels from the
cause to the effect. Good for systems and flows; plan the world layout on paper first.

### Slide-to-scene hybrid
Start from a deck (one HTML section per slide), then promote each slide into a timed scene:
elements enter on words, the slide's chart animates, transitions replace slide changes. The
fastest route from an existing talk to a video; keep the motion per slide to two or three moves
so it does not look like a deck with effects.

### Template series
One composition with `__SLOTS__` (title, number, color, screenshot) rendered N times from a CSV
or JSON: weekly stats, per-country or per-product variants. Golden-test one row; render the rest
in a loop, one at a time.
