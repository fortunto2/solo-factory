# Generated shots (Seedance and the like) without damaging the product

Measured on a run of image-to-video clips of a desktop hardware product, 2026-11. Model: ByteDance Seedance 2.5
(`bytedance/seedance-2.5`) through OpenRouter's video API. `scripts/seedance.py` does one job end to end.

## API and cost

- `POST https://openrouter.ai/api/v1/videos` with `model`, `prompt`, `duration`, `size` (e.g. `1280x720`),
  `generate_audio: false`, `seed`, `frame_images: [{type: image_url, image_url: {url: data:...}, frame_type:
  first_frame | last_frame}]`. Poll `GET /videos/{id}`, download `GET /videos/{id}/content`. A base64 data URL
  works; no hosting needed. Watermark off: `provider.options.byteplus.watermark: false`.
- Billed as video tokens = W x H x 24 fps x seconds / 1024. 720p 5 s = 108,000 tokens = **US$1.165**; 1080p 5 s
  = 243,000 x $0.0000117 = **$2.84**. Render tests at 720p, re-render the keepers at 1080p.
- A square request is billed as 1440x1440 (a 1080x1080 clip cost $2.30 against $0.93 for 1280x720): ask for
  16:9 and crop.
- A model may fly the product out of frame mid-clip; plan to use only the part that holds.
- Run one shot, look at it, then batch. Set a cap per session (a few dollars for tests).

## What keeps the product intact

| Prompt or setup | What happened |
|---|---|
| Light sweep across the product | The logo turned white, then hollow, the wordmark smeared for 1 s. **Light moves only behind the product** |
| "Glow around the device edge" | The black bezel became a neon frame and the screen washed out. Product change: rejected |
| Slow push-in, light in the background only | Logo, LEDs, labels identical in every sampled frame |
| A few degrees of arc | Held. **A real orbit makes the model invent the unseen side**; use a real 360 render instead |
| Asking for 9:16 from a 16:9 frame | Outpainting invents product parts. Crop the source vertical first |
| Small UI text on a screen | Softened or rewritten. Paste the real screen back (`screen_paste.py`) |

Check: stills at 0/25/50/75/98% of every clip plus crops of the logo at several moments, at full resolution.
A pixel diff says nothing once the camera moves.

## Real places: Blender plans, the photo is the place

A procedural city reads as a game. The method that keeps the place real:

1. A licensed photo of the real place is the keyframe (log the licence).
2. Blender only plans: camera move, product path, light trail, rendered on a transparent background with a
   camera matched to the photo.
3. Composite render over photo = `first_frame` (and the end pose over the same or the next photo = `last_frame`).
4. Prompt the motion only: "camera glides forward between the buildings, city lights alive, the device and its
   green trail unchanged". Keep the product small.
5. Paste your render of the product back over the generated one in every frame, located by template matching
   (median match 0.89-0.94 measured): the city motion and the trail are the model's, the product is yours.
   Light the render like the street, not the studio, or it sits on top of the picture.

Landing, close-ups and anything with connectors stay real footage or your own render, never generated.

## Blockout to photoreal (anything that is not the product)

Supporting objects (other people's cameras, microphones, monitors, a cluttered desk, the "before" mess) may be
generated photoreal; a grey 3D blockout of them looks like a placeholder and was rejected as such.

1. Blender blockout: layout, camera, motion, the product as your own render. Render the first and last pose of
   each shot.
2. Restyle each keyframe with an image model ("turn this 3D blockout into a photograph: real broadcast cameras on
   tripods, ... keep the composition and positions"), then paste your product render back into it.
3. Video model with `first_frame` + `last_frame` between the restyled keyframes; transitions (many objects
   collapsing into one) are exactly what it is good at.
4. Paste the product back per frame. Gate stills of every clip.
