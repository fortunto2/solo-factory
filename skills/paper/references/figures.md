# Figures, tables and schematics

A reader looks at the figures before the methods. If the main claim is a pattern,
a comparison or a distribution, show it. A paragraph of numbers is the fallback, not
the default.

## When to use what

| Content | Form |
|---|---|
| The main claim, a comparison, a trend, a distribution | Figure |
| Exact values across several dimensions, a handful of rows | Table |
| One or two values | A sentence |
| How the method or pipeline works | Schematic (Figure 1 or 2) |
| The same result for press, blog, social | Infographic version of the same figure |

Do not show the same data as prose, a table and a figure. Pick the form that carries it
best. A paper with a measured result and no figure, or a methods section with no
schematic, needs a reason.

## One message per figure

Write the message as a sentence before plotting ("Share X doubles after the rescan").
That sentence becomes the start of the caption. If a figure needs two messages, make two
figures or two clearly separated panels.

Caption: the first sentence states the result, then what is plotted, units, scope (which
records, which method), the uncertainty definition and n. A reader who skips the text
understands the figure from the caption alone. No title inside the image; the caption is
the title.

## Chart choice

| Data | Chart |
|---|---|
| Trend over time or steps | Line |
| Compare categories | Grouped or horizontal bar, sorted, zero baseline |
| Distribution | Histogram, box or violin, with raw points when n is small |
| Relationship | Scatter, with a fit only if it is a verified analysis |
| Grid of values | Heatmap with labelled scale |
| Parts of a whole | Stacked bar, not pie |
| Many categories, one metric | Horizontal bar, direct labels |

Honest encoding: bars start at zero; log axes are labelled; uncertainty is named (SD,
SE, 95% CI) with n; missing data is shown as missing, not zero; no dual axes unless the
units force it; no 3D; area scales with value. Never drop or adjust points to improve
the picture.

## Technical standard (LaTeX figures)

- **Vector PDF** for plots and diagrams (`savefig("fig.pdf")`); PNG at 300 dpi or more only
  for photographs and screenshots. Embed fonts (`pdf.fonttype: 42`).
- **matplotlib with one fixed style file** (`paper.mplstyle`) shared by all figures:
  serif font matching the body, font size at or above the body footnote size at final
  width, thin spines, no top/right spines, legend without frame. Size the figure to the
  column width (single column about 3.3 in, full width about 6.8 in; article class about 6 in).
- **Colourblind-safe palette**: Okabe-Ito or Paul Tol, plus a second cue (marker, line
  style, direct label). It must still read in greyscale. Highlight the result with one
  accent colour and keep the comparison in muted grey.
- **Data and script in the repo**: `figures/data/<name>.csv` (the exact numbers plotted)
  and `figures/make_<name>.py`, run by one command (`make figures`). A figure with no
  script is not reproducible and cannot be corrected after a rescan.
- Include with `\includegraphics[width=\columnwidth]{figures/<name>.pdf}` and a
  `\label`; refer to every figure in the text before it appears.

Minimal style skeleton:

```python
import matplotlib as mpl
mpl.rcParams.update({
    "font.family": "serif", "font.size": 9, "axes.labelsize": 9,
    "legend.fontsize": 8, "legend.frameon": False,
    "axes.spines.top": False, "axes.spines.right": False,
    "axes.prop_cycle": mpl.cycler(color=[  # Okabe-Ito
        "#0072B2", "#E69F00", "#009E73", "#D55E00", "#56B4E9", "#CC79A7", "#F0E442", "#000000"]),
    "pdf.fonttype": 42, "savefig.bbox": "tight", "figure.figsize": (3.3, 2.3),
})
```

## Schematics

A diagram of the method (inputs, steps, outputs, where the measurement happens) belongs
in the first two pages when the method is not standard. Draw it with TikZ, Mermaid
rendered to PDF/SVG, or a vector tool; label boxes with the names used in the text.
Raster, AI-generated art is acceptable only for the blog or social version, never as the
paper's figure, and every label in it must be proofread against the paper.

## Tables

`booktabs`, no vertical rules, caption above, scope and units in the caption, one
precision per column, best value in bold, direction arrows for metrics, header cells that
do not wrap mid-word, column widths proportional to content. Percentages can be
recomputed from the stated numerator and denominator.

## Blog, social and press version

Same data and script, a second output: a larger-type variant of the paper's figure.

- Format 16:9 (blog, slides, link preview) or 1:1 (social feed); export PNG at 2x, plus
  SVG when the platform takes it.
- Body text at least 24 px at final size, one headline number or sentence, no legend if a
  direct label works, title in the image allowed here (the caption rule is for the paper).
- A footer with source, scope and date ("<n> records, method A, measured 2026-11") and a
  link to the paper or DOI.
- Press CSV: the exact plotted numbers, with a column describing scope. The press CSV, the
  blog figure and the paper figure are built from the same data file, so they cannot drift.
- The infographic repeats only numbers that appear in the paper with the same scope.

Generate it with the same script and a `--social` flag that switches the style (fonts,
sizes, aspect ratio), not with a separate hand-edited copy.

## Figure checklist

- [ ] The main claim has a figure or table, not only a paragraph.
- [ ] One message per figure, stated in the first sentence of the caption.
- [ ] Caption stands alone (result, scope, units, uncertainty, n).
- [ ] Vector PDF, fixed style, colourblind-safe palette, readable in greyscale.
- [ ] Font size legible at final width; axis labels clear of ticks.
- [ ] Data CSV and the script that builds it are in the repo; `make figures` rebuilds all.
- [ ] Blog/social variant (16:9 or 1:1) built from the same data and script.
- [ ] Every number printed in a figure matches the text and `numbers.csv` (the final
      reviewer checks this against the data, not against the picture).
- [ ] The rendered PDF page was rasterised and looked at.
