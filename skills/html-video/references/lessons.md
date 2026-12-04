# Lessons from a 3-minute voiced explainer

What one finished explainer (8 scenes, 3:06, 1920x1080, voice-over, captions, particles, music,
sound effects) taught. Each lesson cost a re-render or a wrong frame first.

## Pipeline: voice first, picture hangs on it

```
vo/sNN.txt ──TTS──> vo/sNN.wav ──atempo──> vo/sNN_fast.wav ──mix──> vo/voiceover.wav + vo/plan.json
                                                    └─whisper word timestamps─> captions.json
src/index.template.html + plan.json + captions.json ──build.py──> index.html ──check/snapshot/render──> mp4
music/score.py (reads plan.json) ──synth──> music.wav ─┐
sfx/cues (animation times) ──synth──> sfx.wav ─────────┴─ffmpeg amix (video copy)──> final mp4
```

- **The voice sets the clock.** Render each scene's voice clip, speed it up once with
  `ffmpeg -af atempo=1.10` (TTS reads slowly; 1.05-1.15 stays natural), lay clips back to back with
  a fixed gap, and write `plan.json`: per scene `scene_start`, `clip_start`, `clip_end`,
  `scene_end`. Nothing in the picture has a hard-coded absolute time.
- **`A(scene, t)` = `plan[scene-1].clip_start + t`.** Every tween is placed at a word: read `t`
  from the whisper word timestamps of that scene's clip. When one line is re-voiced, only that
  scene's numbers move and the rest of the film stays in sync.
- **Template in, page out.** `build.py` fills `__S1__`, `__PLAN__`, `__CAPS__`… into
  `src/index.template.html` and writes `index.html`. Never edit the generated page; the next
  build overwrites it.
- **Captions from the script, timing from whisper.** Whisper's text has recognition errors and
  spelled-out numbers; the script has neither. Take the display text from the script (numbers
  as digits via a spoken→display table), and the timing from whisper words.
- **Read the TTS back.** Run whisper on every new clip and diff against the script before
  building on it. A wrong word found after the render costs a render; most "mismatches" are
  recognition errors (brand names, URLs), so listen to those spots instead of re-voicing.

## Picture

- **The first 5 seconds are a hook, not a title card.** What worked: a bright full-frame color
  with words popping in one at a time, then fast cuts (about 0.4 s each) of real screenshots
  with a small zoom/rotate and a white flash on each cut, a big counter running up over them,
  then one visual payoff (particles converging on an object that cracks). A single sentence on
  a dark card lost viewers in the first test.
- **Motion graphics, not slides.** Draw the mechanism: an envelope flying, a stamp landing, a
  query dot travelling to a server and a key flying back, thousands of dots converging on one
  shared object. A scene where only text fades in reads as a slide deck.
- **Particles on one canvas, driven by timeline time.** A single `<canvas>` repainted from
  `draw(T)` where `T` comes from a tween on a plain object (`tl.to(clock, {t: LEN, duration: LEN,
  ease: "none", onUpdate: () => draw(clock.t)})`). Positions come from a seeded PRNG (mulberry32
  with a fixed seed), so frame N is identical on every render. Never `Math.random()` or
  `requestAnimationFrame` state.
- **Scale the count honestly.** "One dot = 10 domains" (2,715 dots for 27,153) keeps the canvas
  fast and the claim true; say the ratio on screen or in the voice.
- **Counters lie in stills.** A frame grabbed mid-tween shows a number nobody said (18,669 on the
  way to 27,153), and reviewers flag it as a wrong fact. Check frames after the tween ends, and
  hold the final number at least a second.
- **Contact sheets after every build.** `snapshot --at` at the hook, each scene's key moment and
  the end card, then read the sheet. `check` passing says nothing about whether a scene reads.

## Sound

- **Music per scene from the same plan.** Generate the score from `plan.json`: each scene its own
  tempo and groove (driving for the hook, half-time for the explanation, sparse for the doubt
  scene, a resolving progression for the call to action), a cymbal or accent on every cut.
- **Kick only where the meaning turns.** A kick on every beat for three minutes tires the ear
  and fights the voice. Keep hats and pads for motion; put the low hit on scene changes and the
  two or three reveals that matter.
- **Background means background.** Sidechain-duck the music under the voice (compressor keyed by
  the voice-over, about 12 dB of range) and sit it about 14 LU under the voice overall
  (voice near -20 LUFS integrated, music near -34). A first mix 12 LU under was called too loud.
- **Sound effects on animation cues, synthesized.** Take the cue times from the same `A()` calls
  the animation uses and synthesize: whoosh (band-passed noise sweep) for flights and cuts, pop
  (short pitched blip) for words and cards appearing, ticks slowing down for a counter, a rising
  tone for a growing bar or chart, rising blips for blocks stacking up, crack (noise burst plus
  a high ring) for something breaking, a low thud for a stamp, key clicks for typing. Synthesis
  keeps them in sync, license-free and reproducible. Keep them under the voice too.
- **Mix without re-encoding the picture.** `ffmpeg -i video.mp4 -i music.wav -filter_complex
  "[1:a]volume=-5.5dB[m];[0:a][m]amix=inputs=2:duration=first:normalize=0[a]" -map 0:v -map "[a]"
  -c:v copy -c:a aac -movflags +faststart out.mp4`. `normalize=0` keeps the voice level; a level
  change is a seconds-long remix, not a render.

## Delivery

- **`-movflags +faststart`** on every file that will be streamed or sent in a chat.
- **Telegram via Telethon shows a video as a square** unless you pass
  `DocumentAttributeVideo(duration, w, h, supports_streaming=True)` and a thumbnail. Bot API
  `sendVideo` needs `width`/`height` for the same reason.
- **Thumbnail = first frame unless set.** If the hook starts on a flat color, upload a separate
  thumbnail for YouTube.

## Process

- **One render at a time, under `nice`.** A render saturates the CPU (one Chrome per worker plus
  FFmpeg); two at once on a laptop made both slow and the machine unusable.
- **Facts only from the source documents.** Every number in the voice, captions and cards comes
  from the paper, the blog post or the data files, never from memory or an earlier draft of the
  script. Grep the number in the sources before it goes into a line.
- **A rebuild recipe in the project's `CLAUDE.md`**, one line per step, so the next session
  re-voices one scene without rediscovering the chain.
