# Reviewing a moving picture and its soundtrack

Use Video Understanding when available and permitted for the material. Apply the project's local-only and consent constraints to proxies as well as originals. A silent file needs picture review. Audio alone can ride on a neutral still with a matching duration if the tool requires a video stream.

1. Read metadata first. Record duration, source frame rate, dimensions, rotation and audio tracks. Reuse the source reference for additional windows of that file. A new export needs a new reference.
2. Review a time-stamped overview with audio. Check the actual returned time range, audio status and continuation cursor. Continue through the tail and any gaps. Inspect critical transitions at higher sampling rates, including the frames immediately before and after the cut.
3. If decoding fails, make a local H.264 preview with AAC, the same timeline and aspect ratio. Preserve frame rate when judging motion. Retry on that file. For large exports use a smaller frame size, then inspect typography and details at master resolution. A reduced frame rate is suitable for blocking only.
4. If the tool is unavailable, use a local player, frame sequences, waveform, loudness and stream reports. State exactly what was seen and heard. A contact sheet alone cannot establish smooth movement, timing or audio quality.
5. For a requested critic pass, give an independent reviewer the brief, reference and playable export. Request timecodes, the perceived action and the most consequential fix. Keep a record per round with version, finding, change and evidence from the next render. Count a round only after review, revision and reinspection. Compare alternatives under the same viewing conditions.
6. Reopen the encoded delivery artifact. Check framing at phone size, unintended blank frames, stale labels, simulation disclosure, music rights, sync and the final hold. Inspect sound-off comprehension separately. Report partial coverage honestly.

Useful local measurements, with `file` set to the delivery path.

```sh
ffprobe -v error -show_streams -show_format -of json "$file"
ffmpeg -hide_banner -i "$file" -vn -af ebur128=peak=true -f null -
```

Run the second command only for material with audio. Read both integrated loudness and true peak against the destination specification.
