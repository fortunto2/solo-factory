---
name: solo-video-promo
description: Plan or render a product demo, launch film or cinematic 3D promo from the product, its brand assets and existing production tools. Use when user says "promo video", "video script", "storyboard", "demo video", "product video plan", "сделай проморолик", "ролик про приложение", "3D промо продукта". Do NOT use for paid creative variants (use /ad-video), editing a personal vlog (use /video-edit) or social copy (use /content-gen).
license: MIT
metadata:
  author: fortunto2
  version: "2.1.0"
  openclaw:
    emoji: "🎥"
argument-hint: "<project-name>"
---

# /video-promo

> **Studio first.** If the machine has SuperDuper Studio (a `studio` skill, or `command -v studio`), start the job there:
> it routes the film to its own commands, prices paid steps and logs what it could not do. This skill is the method for its part.


## Choose the deliverable

Use the brief and current project to identify the audience, action, channel, duration and requested artifact. Ask only about blocking gaps. Preserve any approved model, shot, score or edit while revising the rejected part.

- For a script or plan, write the shot list to the requested destination or `docs/video-promo.md`. Include time ranges, action, audio, proof of the claim and source assets. Add a Remotion composition spec or Montage config when the project uses it. Stop at the requested planning artifact.
- For a finished video, take the shot list through rendering, sound, review and delivery. Work in a private project workspace. Keep the render command and editable sources. Sending and publishing each require their own authorization.

## Find the production system

Read project instructions, README, brief and product code. If available use `project_info`, `symbol_search` and `kb_search` to locate prior campaigns and shared production repos. Otherwise inspect the checkout, documented sibling projects and asset manifests.

1. Find the brand kit, vector marks, font files, colour stops, motion specs, prior accepted exports, editable scenes and the original music project. Check usage rights. Keep personal footage and contact information out of public repos.
2. Look for Super Studio or another existing render pipeline, its templates, scenes, scripts and CLI. Reproduce a baseline with the closest working engine. Compare the same shot at the same size before replacing a working approach.
3. Check the live interface or supplied screen recording against source geometry, official screenshots and current feature behaviour. Identify simulations and composite imagery. Show the difference between an illustrative scene and actual product output.
4. For video or audio inputs, previews and exports use [media review](references/media-review.md). For 3D, motion graphics or a soundtrack use [motion direction](references/motion-direction.md).

## Direct the film

Decide what each shot proves. A pointed tool demo can show the obstacle, a real action, the measured result and the next step. A cinematic product film can move from a striking result to the action that created it. Preserve the channel’s frame shape, safe areas and sound-off legibility.

For a tool demo, the following checks apply where the product makes the corresponding claim.

1. **Draw the problem.** Open on the pain as the viewer meets it in their own day (a feed that crops
   the video, an upload that refuses the file). An icon is not a problem.
2. **The example first.** Right after the problem, the real before → after from a real run. If a
   viewer asks "so where is the result?", the film failed.
3. **Show sound as sound.** Audio features get waveforms, before and after.
4. **Big text.** Any caption or subtitle in the film reads at a glance on a phone.
5. **No error on camera.** Script the recording to refuse a failed run; give the product the inputs
   it needs (a video *with* sound, real speech, the second file it asks for).
6. **Film only the product.** Mark the product's root element in the markup (e.g.
   `data-film="subject"`) and record that block alone, scaled to the frame: no footer, nav,
   install banner or article.
7. **Many options, shown many.** If the value is choice, flip through the choices fast.
8. **Check weak results against the real product.** Report a defect and change product code only within the assigned scope.
9. **Let sound be heard.** An audio feature plays its before and after out loud while the narration
   pauses and the music ducks; level both by one gain, so a quiet "before" stays quiet.
10. **Contrast for a viewer who is not trying.** Pick inputs and settings that make the change
    obvious (a heavy file to compress, 4x not 2x); put the numbers (size, percent) on screen, big.
11. **One picture when one is enough.** An overlay reads in the result alone; a product whose result
    is its own screen opens on that screen.
12. **No cut inside an example clip**, unless the feature is about cuts.
13. **Every number on screen is measured from the real run**, never written in hope.

Before showing a film, look at its frames yourself: problem recognisable from frame 1, real
before/after right after it, text readable, no error or blank frame or stray person, makes sense
with the sound off. Fix what is fixable and rebuild; leave only taste to the human.

## Finish

Render the requested master. Include the reproducible scene or edit, mix, music and rights notes as appropriate. Inspect the exact encoded delivery copy, including the opening, every risky transition, and the last audible tail. Report duration, size, frame rate, remaining limits and where the files are. Confirm delivery only from a receipt. Keep discarded drafts out of publication queues.
