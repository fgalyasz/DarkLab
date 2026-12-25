# Technical Addendum — DarkLab v2 (`prd-DarkLab-v2-apple-photos-ai`)

## 1. `PHAdjustmentData` Round-Trip Contract

- `formatIdentifier`: `"com.tenprintsoftware.darklab.recipe"`
- `formatVersion`: `"2.0"`
- `data`: UTF-8 JSON encoding of `EditRecipe` (compact, deterministic key ordering).
- `canHandleAdjustmentData(_ adjustmentData: PHAdjustmentData) -> Bool`: returns `true` iff `formatIdentifier == "com.tenprintsoftware.darklab.recipe"` and major version `== 2`.
- If `canHandleAdjustmentData` returns `false` and `adjustmentData` is non-nil (edited by Apple Photos or another third-party editor), DarkLab surfaces a non-destructive prompt ("Edit on top of current Photos render" vs. "Revert to Original and apply DarkLab") instead of silently discarding external edits.

## 2. 14-Stage 16-bit Linear Metal / Core Image Render Pipeline (`RGBAh`)

All interactive previews, Photos save-back renders, and print exports execute in this exact order in `Extended Linear Display P3` (`kCIFormatRGBAh`):
1. Raw / ProRAW / HEIC / HDR Gain Map decode to linear `RGBAh`
2. Lens & Geometry (Straighten, Perspective, Aspect-Ratio Crop)
3. White Balance (`temp`, `tint` Bradford chromatic adaptation)
4. Basic Tone (`exposure`, `contrast`, `highlights`, `shadows`, `whites`, `blacks`)
5. Presence (`texture`, `clarity`, `dehaze`, `vibrance`, `saturation`)
6. Parametric & Point Tone Curves (`RGB`, `R`, `G`, `B`)
7. 8-Band HSL Color Mixer (`Red`, `Orange`, `Yellow`, `Green`, `Aqua`, `Blue`, `Purple`, `Magenta` — Hue, Saturation, Luminance)
8. 4-Way Color Grading Wheels (`Shadows`, `Midtones`, `Highlights`, `Global` + `Balance`, `Blending`)
9. Local Semantic & Geometric Masks (`Subject`, `Sky`, `Background`, `Skin`, `Brush`, `Linear`, `Radial`)
10. AI Super Resolution & De-Smartphone Detail Restoration (when enabled / export-intent)
11. Detail: Natural Sharpening & Luminance/Color Noise Reduction
12. Post-Crop Vignetting
13. First-Class Organic Film Grain (`filmGrainKernel`: multi-octave value/simplex noise, luminance-weighted `shadowWeight` / `midtoneWeight` / `highlightWeight`, `size`, `roughness`, `chromaticity`, deterministic `seed`)
14. Output Color Management & Media Sharpening (`Display P3`, `sRGB`, or `Adobe RGB` ICC profile + Matte/Glossy print sharpening)

## 3. Semantic Target-Aware Batch Tone Matching Math

- Pixels inside the selected semantic mask (`Skin Tones` via Vision face/skin mask, `Sky & Foliage`, `Global`, or `Custom Region`) are converted from linear sRGB/P3 to **OKLab** (`L`, `a`, `b`).
- Compute robust trimmed mean (`10%`–`90%` percentile) and spread (`IQR`) for `(L_ref, a_ref, b_ref)` and `(L_tgt, a_tgt, b_tgt)`.
- Solve closed-form deltas mapped to editable `EditRecipe` parameters:
  - `ΔL` → `exposure` + `highlights`/`shadows` balance
  - `Δb` (blue-yellow axis) → `temp`
  - `Δa` (green-magenta axis) → `tint`
  - Residual skin hue/chroma delta → `hsl.orange` / `hsl.red`
- Guardrails clamp `|Δexposure| <= 2.5 EV`, `|Δtemp| <= 2500 K`, `|Δtint| <= 60`, and flag outliers when `ΔE_OKLab > 0.25`.

## 4. Normalize-Then-Stylize Pipeline

1. **Normalize:** Solve per-photo neutral `exposure` and `temp`/`tint` toward a balanced mid-tone anchor.
2. **Stylize:** Apply the target style's tone curve, HSL shifts, 4-way color grading, matte black lift, and organic film grain scaled by `styleIntensity` (`0.0...1.0`).
3. **Protect Skin Tones:** When enabled, blend face/skin mask regions back toward normalized natural skin chroma (`hsl.orange` / `colorGrading` attenuation) to prevent unnatural vintage color casts on faces.

## 5. Tiled CoreML Super Resolution & A4/A3 DPI Formulas

- **Tile geometry:** `512×512` input tiles with `64 px` overlap (`384 px` stride), blended using a separable 2D Hann window (`w(x) = 0.5 * (1 - cos(2πx / N))`) to eliminate tile seams while capping peak memory `< 1.5 GB`.
- **Effective DPI formula:**
  - `effectiveDPI_x = croppedPixelWidth / (targetWidthMM / 25.4)`
  - `effectiveDPI_y = croppedPixelHeight / (targetHeightMM / 25.4)`
  - `effectiveDPI = min(effectiveDPI_x, effectiveDPI_y)`
  - Standard targets at `300 DPI`: **A4** (`210×297 mm` → `2480×3508 px`), **A3** (`297×420 mm` → `3508×4961 px`), **A2** (`420×594 mm` → `4961×7016 px`), **10×15 cm** (`100×150 mm` → `1181×1772 px`).
  - Readiness recommendation: `effectiveDPI >= 300` → Ready (`1x`); `150 <= effectiveDPI < 300` → Recommend `2x AI Super-Res`; `effectiveDPI < 150` → Recommend `4x AI Super-Res`.
