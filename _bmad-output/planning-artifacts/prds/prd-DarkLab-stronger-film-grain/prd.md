# PRD — DarkLab v2.5.2: Calibrated & Stronger Organic Film Grain

- **Track:** Fix
- **Version:** 2.5.2 (refined in 2.5.3)
- **Status:** Approved
- **Related ADR:** `ADR-224`

## Problem Statement
Organic film grain renders too subtly across all manual slider values (`amount`, `size`, `roughness`, `chromaticity`) and all built-in `FilmGrainPreset` presets (`Natural Camera Sensor`, `Portra 400 Fine`, `Cinestill 800T`, `Tri-X 400 Classic`). Two root causes compound:
1. Summing 3 quintic noise octaves attenuates RMS amplitude (`~0.153`) while `strength = amount * (0.28 + 0.16 * roughness) * env` and fine crystal periods (`0.85...3.6 * resScale`) wash out on Retina/Fit-to-Window scaling. Meanwhile, reusing `n3` for `clumpMod` can introduce slight mean luminance drift, and `chromaticity` mixes away luminance grain contrast.
2. Built-in `FilmGrainPreset` `amount` values (`0.16`, `0.28`, `0.42`, `0.52`) sit too low on the `0...1` slider scale.

## Functional Requirements

### `FR-443` — Calibrated Zero-Mean Multi-Octave Film Grain Strength & Crystal Scale
- `filmGrainKernel` (`MetalKernelLibrary.swift`) and its CPU fallback (`FilmGrainStage.swift`) MUST use an independent 4th clump noise field (`nClump`, seed `^ 0x27D4EB2D`) to modulate grain clumping without introducing mean luminance shift.
- Spectral octave weights MUST adapt smoothly with `roughness` (`w1 = mix(0.68, 0.46, rgh)`, `w2 = 0.44`, `w3 = mix(0.22, 0.48, rgh)`, scaled by `1.25`).
- Resolution-aware crystal period MUST use `mix(1.15, 4.6, clamp(size, 0, 1)) * resScale` with a `0.65` minimum floor so fine grain stays legible under Retina preview scaling.
- Grain strength MUST use `clamp(amount, 0, 1) * (0.40 + 0.16 * rgh) * env` with smooth shadow/highlight rolloff (`smoothstep(0, 0.06, lum) * (1 - smoothstep(0.92, 1.0, lum))`, clamped `0.02...1.30`) so grain is clearly visible across low, mid, and high settings without shadow or highlight clipping.

### `FR-444` — Zero-Luminance-Drift Color Dye Clouds
- Color dye clouds MUST subtract their own Rec.709 luminance (`dyeChroma = (dye - dot(dye, lumaWeights)) * 1.35`) and add `dyeChroma * clamp(chromaticity, 0, 1)` onto `float3(mono)` so color film presets retain 100% monochrome luminance grain contrast while adding authentic RGB dye separation.

### `FR-445` — Raised Calibrated Built-In Film Grain Presets
- `FilmGrainPreset` (`Packages/DarkLabCore/Sources/DarkLabCore/Presets/FilmGrainPreset.swift`) MUST raise and calibrate the four built-in presets:
  - `naturalSensor`: `amount: 0.28, size: 0.28, roughness: 0.30, shadowWeight: 0.45, midtoneWeight: 0.85, highlightWeight: 0.15, chromaticity: 0.10`
  - `portra400Fine`: `amount: 0.46, size: 0.36, roughness: 0.42, shadowWeight: 0.65, midtoneWeight: 1.0, highlightWeight: 0.25, chromaticity: 0.18`
  - `cinestill800T`: `amount: 0.62, size: 0.48, roughness: 0.58, shadowWeight: 0.85, midtoneWeight: 1.0, highlightWeight: 0.32, chromaticity: 0.28`
  - `triX400`: `amount: 0.76, size: 0.56, roughness: 0.72, shadowWeight: 0.90, midtoneWeight: 1.0, highlightWeight: 0.35, chromaticity: 0.0`

## Acceptance Criteria
1. All 4 built-in `FilmGrainPreset`s show monotonically increasing sRGB std-dev on a mid-gray patch (`natural > 0.018`, `portra > 0.040`, `cinestill > 0.062`, `triX > 0.085`) with `abs(mean - baseMean) <= 0.025`.
2. Max grain (`amount = 1.0`) achieves `stdDev > 0.105` with `abs(mean - baseMean) <= 0.035`.
3. `chromaticity > 0` increases R-B channel difference std-dev (`> 0.035` at `0.8`) with zero luminance drift (`<= 0.015`).
4. `testContrastAndAutoDevelopPreserveShadowDetail` passes with `0.0` shadow/highlight clipping.
5. Metal GPU kernel and `FilmGrainStage` CPU fallback implement identical math, and all `DarkLab*` + `DarkLabTether` Swift tests pass with zero warnings.
