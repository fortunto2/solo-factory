# Stills: HTML template, headless Chrome, a ground that does not look cheap

## Build

One HTML file per still at 1080x1350 CSS px, rendered at 2x (1440x1800 is Meta's feed sweet spot after scaling):

```bash
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --hide-scrollbars \
  --force-device-scale-factor=1.3333 --window-size=1080,1350 --virtual-time-budget=8000 \
  --screenshot=out.png "file://$PWD/still.html"
```

Brand fonts via `@font-face` from a local copy (a licensed font is fetched to a temp folder, never committed).
Wait for fonts with a virtual-time budget, then check the render by eye: a fallback font is the first thing a
brand owner sees.

## Layout

- Photo on top, eyebrow, headline and one line under it (or on it), logo top left. The picture must say the offer
  with the ad's caption cut off.
- No empty band between photo and text, no empty lower third: put the headline there.
- 9:16: keep text and logo out of the top 14%, bottom 35%, 6% each side.
- Google image assets: no text, no logo overlay, no blur; a clean photo of the product or the product in use.

## The ground (what fixed "flat colour looks dirty" and "the photo ends on a hard line")

```css
body{background:
  radial-gradient(70% 40% at 12% 100%, rgba(ACCENT,.13), rgba(ACCENT,0) 70%),   /* faint accent glow */
  radial-gradient(60% 35% at 95% 70%, rgba(SECOND,.18), rgba(SECOND,0) 70%),
  linear-gradient(180deg, #070d10 0%, DARK_BRAND 72%, LIGHTER_BRAND 100%)}
.grain{position:absolute;inset:0;opacity:.07;mix-blend-mode:screen;background-image:url("data:image/svg+xml;utf8,
  <svg xmlns='http://www.w3.org/2000/svg' width='240' height='240'><filter id='n'><feTurbulence type='fractalNoise'
  baseFrequency='.85' numOctaves='2' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 0 0 0 1.4 -.25'/>
  </filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>")}
.photo{-webkit-mask-image:linear-gradient(#000 0,#000 60%,rgba(0,0,0,.55) 80%,transparent 100%);
       mask-image:linear-gradient(#000 0,#000 60%,rgba(0,0,0,.55) 80%,transparent 100%)}
```

Order: ground, grain, photo (masked), logo, text. The grain sits under the photo so the product stays clean.
**Measure sharpness on the photo before the grain**: grain reads as sharpness to blur-based measures.

## Improving your own frame with an image model

A frame grabbed from your own video is often soft. `enhance.py --preset restore|night --keep "<the product, its
logo and lettering>"` sends it to an image model (about US$0.12 a 4K image). Then, every time:

1. `screen_paste.py` puts the real screen back (models rewrite small UI text);
2. `quality.py compare source edit` and a look at the logo, lettering, labels and ports at 100%;
3. `quality.py still` on the result: edge width should drop (measured 5.9 to 4.8 px restore, 4.2 px night).

Never ask a model to draw the product, add parts, or change its colour.
