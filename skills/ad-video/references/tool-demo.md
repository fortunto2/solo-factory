# Recipe: tool-demo (a free web tool, ~20-30 s Short + a 16:9 cut for its page)

Job: traffic from YouTube Shorts to the tool's page. One command per tool in SuperDuperAI Studio:
`studio tool-demo <project dir> <slug>` reads `briefs/<slug>.json` and a product with a web demo scenario.

## Order of the film

| Slide | Seconds | What |
|---|---|---|
| `rings` hook | ~4 | The result first: kicker + big number + unit + a pill with the tool's name. Frame 0 is the thumbnail and the og card, so the number and the name are on screen at frame 0 |
| `web` x 2-3 | 3-5 each | The live tool recorded doing it, one step per slide, a chip "1 Drop a video", a motif on the brand's wheel (pulse on the beat, an arc per item found, pictures flying in) |
| `rings` end | ~4 | The logo resolves, the URL with its last segment in the gradient, "free · in your browser · nothing uploaded" |

Slide length comes from its voice line (+0.2 s lead, +0.45 s tail), never over 60 s in total.

## Steps the command takes

1. **Fixtures**: synthetic input made by ffmpeg generators (no faces, no rights to clear). Pick ones the tool
   answers exactly: a noise generator (cellular automaton) made a scene detector find a cut inside a shot,
   so the hook's "9 shots" disagreed with the tool's "10". The hook's number must be the tool's own answer.
2. **Capture** (web door, Playwright in the installed Chrome): a scenario of steps (`scroll`, `files`, `until`,
   `select`, `download`, `mark`) at a phone viewport (470x665 @2) for 9:16 and 960x540 @2 for 16:9. Pass
   `--force-device-scale-factor`: without it the DevTools screencast sends CSS pixels (470 wide), blurry in a
   940-wide card. Block analytics during the run, so a demo is not a visitor. Marks name the moments slides cut on.
3. **Voice**, one line per slide, paid engine through the spend gate (estimated, approved by a human, then made).
   Trim, `atempo` 1.1, compress and level each line to -16 LUFS: a peaky voice under quiet music otherwise lands
   the master 1.3 LU short after the limiter.
4. **Captions** from the voice heard back (word times), 4 words a chunk on 9:16 (below the card, above the
   bottom 25%), 7 on 16:9; the spoken word in the brand gradient; not over the hook or end card.
5. **Sound**: music at about -34 LUFS under a -16 LUFS mix (gain 0.12 for a -14 LUFS track), a synth hit on
   the sting, a whoosh under each cut, a pop when the logo locks.
6. **Render** 9:16 and 16:9 from the same slides; the render's invariants (size, length, loudness) must pass.
7. **Stills** from the 16:9 hook frame: og 1200x630, thumbnail 1280x720, poster. **youtube.md**: title on the
   query people type, description, the tool URL with `utm_source=youtube&utm_medium=video&utm_campaign=<slug>`,
   an app link with its own campaign token, tags, the script with times.

## On the page

16:9 re-encoded to 720p, CRF 24, faststart (~2.5 MB for 20 s), below the tool, `preload="none"` + poster, no
autoplay, one `video_played` event per page view, a `VideoObject` in the JSON-LD, the film's og card on pages in
the film's language only. Serve it as a static file (a Range request must answer 206).

## Checks that caught real defects

- `node --check` on every inline script of the composed page: a `-{x}` with a negative x printed `2--40`, the
  timeline never ran, the page rendered static and passed every film invariant.
- A voice `file` with no `text` was dropped by the mix: the film had music only and still measured -16 LUFS
  (the master lifted the music). Measure the music alone in the voice gaps, not just the integrated level.
- The sound cache must key a voice file by its bytes, not its path.
