# Quality gate for ad pictures and hook frames

Two ways an ad picture fails: **smeared** (measurable) and **unclear** (a sharp picture nobody scrolling can
read; needs a judge). A third applies to anything a model touched: **unfaithful** (the product changed).

## Measured: `scripts/quality.py`

| Reading | What it is | Use |
|---|---|---|
| `edge_width` | Mean width in px, at 720 px height, of strong edges (a luma climb of 0.12+ between two extremes, with a steep step inside) in the crispest eighth of a 6x6 grid. Marziliano et al. 2002 | **The sharpness reading.** Grain does not improve it; a clean denoised edit does not worsen it |
| `focus` | Crete-Roffet blur (2007) of the crispest eighth of the grid, 0..1 | Ranking frames of one clip only. Grain and noise read as sharp: a grain band under a soft product read 0.10 |
| `contrast` | RMS of luma | Flat or washed-out pictures |
| `flat_share` | Share of an 8x8 grid with almost no edges | Empty space; a big flat share under the product reads "empty" |
| `clip_hi`, `clip_lo` | Share at 250+ / 5 or less | Blown screens, crushed shadows |

Starting calibration (one product, eight stills, the photo area only, human verdicts):

| Verdict | edge_width px |
|---|---|
| Worked in the feed | 3.7, 3.8 |
| Accepted, best of a set | 4.3, 4.4 |
| Rejected as unclear (sharp enough) | 4.9 |
| Rejected as smeared | 5.5, 5.5 |

**Line: 4.5 px.** Recalibrate on your own verdicts and results; the number depends on the camera and the subject.

Rules that cost a retraction: measure the photo area, never the whole canvas (headline letters are the sharpest
thing on it); measure before adding grain; never upscale before measuring (an upscale invents softness).

## Judged: one look at thumbnail size

A vision model sees the picture at 320 px wide, once:

> You see this ad for one second while scrolling. In one sentence each: what is the product, what does it do for
> you, and who is it for? If you cannot tell, say "unclear".

Pass when the answers match the ad's claim. Fail on "unclear", a wrong product category, or an answer about the
background. Checklist by eye: the whole product visible, its screen or lights showing something, a hand or a
person using it, one idea.

## Faithful: after any generated or edited frame

`quality.py compare source edit`: aligns the edit onto the source (SIFT + RANSAC), correlates edge maps.
A sharpen-only edit kept 0.91; a relight 0.66, which the relight alone explains, so the number cannot clear a
picture. Look at every logo, lettering, label, port and screen at 100%.

## Video

The hook frame (first 1-3 s) and the worst frame of every shot get the still checks
(`quality.py frames film.mp4 <from> <to>` lists frames crispest first). Plus: seconds to first product frame,
seconds to brand, mean shot length.

## Calibrate on results, not on taste

Thresholds from a few verdicts are a start. Keep a table: creative, readings, the human verdict, and from the ad
platform CTR and thumb-stop (3-second views / impressions). With about 20 live creatives do not fit a model; use
the readings as gates and ranks. Past about 50, see which readings move the numbers and drop the rest.

## What research says (read 2026-11)

| Source | Finding |
|---|---|
| Li & Xie, *Is a Picture Worth a Thousand Words?*, Journal of Marketing Research 2020 | High-quality, professionally shot pictures raise engagement on Twitter and Instagram in both categories studied; colourfulness helps in one category only; faces and image-text fit help on Twitter, not Instagram |
| Zhang, Lee, Singh, Srinivasan, *What Makes a Good Image?*, Management Science 2022 | Professional photos +8.98% occupancy (7,423 listings); 12 attributes in composition, colour and figure-ground (subject apart from background), most correlate with demand |
| Azimi et al., *Visual appearance of display ads and its effect on CTR*, CIKM 2012 | Visual features of display ads predict CTR |
| *Decoding the Hook*, arXiv 2602.22299 (2026) | Features of the first 3 s of social video ads correlate with conversion per spend |
| *Before the skip option*, Marketing Letters 2026 | 3,498 skippable ads: less facial presence in the first 5 s went with more qualified views |
| *A3: Towards Advertising Aesthetic Assessment*, CVPR 2026 | A model (Qwen3-VL-8B base) scoring ads on nine AIDA-ordered criteria, 0.88 rank correlation with people; weights announced, not yet released at reading |

Figure-ground is the measurable form of "is it clear what it is": the product's share of the frame and its
contrast with what surrounds it. It needs the product's box (a detector or a vision model) and is the next
reading to add.
