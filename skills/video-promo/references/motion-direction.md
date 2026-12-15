# Motion direction for a product film

## Decide what moves

Extract a camera principle, a light behaviour and a pacing decision from the references. Record the sources and build an original scene around the product. Use the design kit's geometry, gradients, type, timing and approved media. Preserve the strongest previous shot as a comparison.

For each beat write the start and end frame, focal subject, visible cause, movement, sound cue and landing. Choose the lens, camera position and target independently. Hold long enough to read the result at the destination size.

## Build a representative shot

- For a physical object use a 3D scene with a real profile, bevels, material response and studio reflections. Validate the silhouette and feature ratios against official screens or source constants. Separate housing, working parts and display. Keep the same object identity through changes in lighting.
- For layered motion use the existing vectors and measured timings. Let a highlight or reflection connect the layers to the product. Check the quietest frame as well as the busiest one.
- For a change of scale, retain a recognisable point across the cut. Add objects that cross at different distances. Test the nearest pass and the farthest view before committing to the trajectory. A camera that stays locked on one point at a fixed distance can conceal the whole movement.
- For a gallery or expandable preview, tie every rendition to the same clip, source time and orientation. Use accurate labels even when grouping dates for a closer look. Check the subject's gesture on both sides of the transition.
- Show an illustrative effect separately from a real capture. Identify simulated imagery on screen when a viewer could mistake it for product output. Preserve attribution and licenses through every crop.

## Work from one clock

Keep the timeline in seconds or frame indices with an explicit conversion. Derive animation, playheads and sound events from the same timeline. Use the actual score or tempo map. For steady tempo, frame zero is time zero and the nearest frame for beat b is `round((start_seconds + b * 60 / bpm) * fps)`. Adjust for one-based render numbering.

Look for the existing theme, MIDI, stems, OpenSoundtrack project and licensed sound kit. Preserve the melody when changing instrumentation unless the brief asks for a new composition. A short contact sound belongs on the physical stop. Use a quieter return for the release. Let direction control stereo position, distance control the level and a fast pass control pitch. Compare the score alone, effects alone and both together.

## Control render cost and revision scope

1. Render stills at the opening, extreme poses, nearest pass, cut boundaries and final hold. Correct silhouette, contrast and collisions first.
2. Render a short motion study with audio at the delivery frame rate. Check it using [media review](media-review.md). A timing issue calls for a new motion sample.
3. Version geometry, camera, textures and mix separately. Re-render only changed shots. Invalidate cached frames when dependencies change. Keep range boundaries unambiguous and verify the final frame count.
4. Store the master, review copy and portable project separately. Include relative paths and unembedded media in the private project bundle. Blender movie textures and image sequences may remain external after packing.

Further reading includes the [VFX interview on spatial time](https://www.fxguide.com/fxfeatured/interstellar-inside-the-black-art/), [Powers of Ten](https://www.eamesoffice.com/the-work/powers-of-ten-brochure/), [Blender film](https://github.com/mromidev/claude-blender-skills/blob/HEAD/skills/blender-film/SKILL.md), [motion design](https://github.com/aminghaseminia/blender-animation-skill/blob/HEAD/skills/motion-design/SKILL.md) and [review loop](https://github.com/whaleyxbt/claude-motion/blob/HEAD/.claude/skills/review-loop/SKILL.md).
