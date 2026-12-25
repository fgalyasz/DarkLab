---
title: DarkLab v2 — Native Apple Photos & On-Device AI Photo Studio
status: final
created: 2026-12-25
updated: 2026-12-25
supersedes: prd-DarkLab-2026-10-10
---

# PRD: DarkLab v2 — Native Apple Photos & On-Device AI Photo Studio

## 0. Document Purpose & Strategic Pivot

This PRD defines **DarkLab v2** (`FR-201` through `FR-230`, `NFR-201` through `NFR-208`) and supersedes the v1 Python/PyQt6 Lightroom Classic catalog clone (`prd-DarkLab-2026-10-10`).

On 2026-12-25, the founder redirected DarkLab to capture a clear market gap:
- **Professional photographers** already default to the Adobe ecosystem.
- **Enthusiast and non-professional iPhone / Apple ecosystem photographers** who store their libraries in Apple Photos have only two practical editing options: Apple Photos' built-in editor and Photomator.
- **Lightroom Classic** cannot natively edit or save back directly into the Apple Photos library without manual export/import friction.
- **DarkLab v2** bridges this gap: Lightroom Classic's precision tone, color, curve, HSL, color grading, masking, and film grain controls inside a Photomator-fast native Swift/Metal app that reads and writes back to Apple Photos non-destructively via `PhotoKit`, powered by **100% on-device AI** between read and save.

## 1. Vision, Target User & Value Proposition

### 1.1 Target User
Enthusiast iPhone and Apple ecosystem photographers (macOS 15+ first, with a shared Swift core designed for future iPadOS/iOS) who shoot portraits, family, travel, and events in HEIC, JPEG, or Apple ProRAW, keep their memories in Apple Photos / iCloud Photos, and want camera-like, cohesive, print-worthy results without Adobe subscriptions or catalog lock-in.

### 1.2 Core Value Proposition
1. **Native Apple Photos Round-Trip:** Browse Apple Photos albums directly, edit non-destructively, and save rendered edits + reversible `PHAdjustmentData` right back into Apple Photos so iCloud Photos syncs them and "Revert to Original" always works. Optional Local Folder mode supports disk folders without a mandatory `.darklab` catalog.
2. **Lightroom Classic Control at Photomator Speed:** 16-bit linear Metal / Core Image pipeline with 60fps sliders, parametric/point tone curves, 8-band HSL, 4-way color grading, local masks, and first-class organic film grain.
3. **The Magic Between Read & Save (7 On-Device AI Pillars):**
   1. **Smart AI Culling:** Select the sharpest, best-framed, eyes-open shots and burst winners.
   2. **AI Auto-Develop ("De-Smartphone"):** Instant natural camera look writing editable sliders and semantic masks.
   3. **Semantic Target-Aware Batch Tone Matching:** Match skin tones, global exposure/WB, sky/foliage, or custom regions across a series.
   4. **Cohesive Batch Style & Look Matching:** Apply curated film looks or match any reference photo using Normalize-Then-Stylize + Skin Tone protection.
   5. **Uniform Aspect-Ratio Smart AI Batch Crop:** Crop a whole selection to one aspect ratio while emphasizing the subject, leveling horizons, and never clipping faces.
   6. **First-Class Organic Film Grain:** Physically-inspired luminance-weighted multi-octave Metal film grain to remove clinical smartphone sharpness.
   7. **On-Device AI Super Resolution & A4/A3 Print Readiness:** 2x/4x tiled CoreML upscaling, De-Smartphone halo cleanup, and 300 DPI A4/A3 print-ready output.

## 2. Explicit Non-Goals / Out of Scope

- **No Adobe `.lrcat` catalog import** and no promise of pixel-identical Adobe rendering.
- **No mandatory `.darklab` catalog import** for Apple Photos workflows.
- **No unused Lightroom Classic modules:** `Map`, `Book`, `Slideshow`, and `Web` are removed. The studio focuses on 3 streamlined surfaces: **Library/Photos Browser**, **Develop & AI Magic Studio**, and **Save Back / Print & Export**.
- **No cloud photo uploads or cloud AI inference:** All AI models and image processing run 100% locally on-device (CoreML / Apple Neural Engine / Vision / Metal).
- **No Windows or Linux desktop port in v2** (explicit founder-approved Apple ecosystem exception due to native Apple Photos `PhotoKit` round-trip).
- **No video editing in v2.0.**

## 3. Functional Requirements (`FR-201` – `FR-230`)

### 3.1 Shared Apple-Ecosystem Architecture & Storage

#### FR-201: Shared Swift 6 Multi-Package Core
DarkLab v2 is structured into four shared Swift 6 packages (`DarkLabCore`, `DarkLabRender`, `DarkLabAI`, `DarkLabPhotos`) consumed by `Apps/DarkLabMac` (macOS 15+ first) and structured for `Apps/DarkLabIOS` (future iPadOS/iOS) to reuse 90%+ of domain, render, AI, and PhotoKit code.
- **Consequence:** `DarkLabCore` compiles with zero `SwiftUI`, `AppKit`, `UIKit`, or `PhotoKit` imports and passes `swift test` headlessly.

#### FR-202: Native Apple Photos Library Browsing
`DarkLabPhotos` enumerates Apple Photos collections (`Recents`, `Favorites`, User Albums, Smart Albums, Bursts) and surfaces asset metadata (`HEIC`, `ProRAW`, `Live Photo`, `iCloud-only` badges) while gracefully handling macOS TCC authorization (`notDetermined`, `authorized`, `limited`, `denied`).
- **Consequence:** Denying or limiting access shows an actionable permission recovery view without crashing; authorized libraries load grids without blocking the main thread.

#### FR-203: Non-Destructive Apple Photos Round-Trip Save-Back
Saving an edited photo writes back to Apple Photos via `PHContentEditingInput` and `PHContentEditingOutput`, embedding `PHAdjustmentData` with `formatIdentifier = "com.tenprintsoftware.darklab.recipe"` and `formatVersion = "2.0"` alongside a full-resolution rendered JPEG/HEIF image.
- **Consequence:** Reopening the photo in DarkLab restores the exact `EditRecipe` sliders, crop, masks, and AI adjustments; choosing "Revert to Original" in Apple Photos restores the untouched original; external edits detected via `canHandleAdjustmentData` trigger a safe non-destructive choice instead of silent overwrite.

#### FR-204: Batch Save Back to Apple Photos
Users can save all edited/AI-processed selected photos back to Apple Photos in a single batch operation with bounded concurrency, live progress HUD, cancellation, and per-asset atomic commits.
- **Consequence:** Canceling or encountering a single asset failure (e.g., offline iCloud asset) does not corrupt already-committed assets and reports a clear per-asset summary.

#### FR-205: Optional Local Folder Mode
Users can open any macOS folder via `NSOpenPanel` persisted with Security-Scoped Bookmarks, browse images recursively, and store non-destructive edits in `.darklab-edit.json` sidecar files beside immutable originals, exporting to JPEG, HEIF, TIFF, or PNG.
- **Consequence:** Original files in local folders are never opened for write; their SHA-256 hashes remain identical before and after edit/export.

### 3.2 Studio Shell, 16-bit Metal Develop Engine & Organic Film Grain

#### FR-206: Photomator-Class macOS Studio Shell & Photos Editing Extension
`Apps/DarkLabMac` provides a 3-surface SwiftUI + Metal workspace (Albums/Folders Sidebar, Library Grid + Filmstrip, Develop Canvas + Inspector), Before/After split & press-hold (`\`), Fit/1:1 zoom, keyboard shortcuts, and a macOS Photos Editing Extension (`PHContentEditingController`).
- **Consequence:** Interactive canvas pan/zoom and Before/After toggle respond immediately without stalling slider drags.

#### FR-207: Complete Lightroom Classic-Caliber `EditRecipe`
`EditRecipe` (`Codable`, `Equatable`, `Sendable`, version `2.0`) models: White Balance (`temp`, `tint`, eyedropper), Basic Tone (`exposure`, `contrast`, `highlights`, `shadows`, `whites`, `blacks`), Presence (`texture`, `clarity`, `dehaze`, `vibrance`, `saturation`), Tone Curve (Parametric + RGB/R/G/B Point curves), 8-Band HSL Color Mixer, 4-Way Color Grading Wheels + Balance/Blending, Detail (`sharpening`, `luminanceNR`, `colorNR`), Geometry (`cropRect`, `straightenAngle`, `verticalPerspective`, `horizontalPerspective`, `aspectRatio`), Local Masks (`subject`, `sky`, `background`, `skin`, `brush`, `linearGradient`, `radialGradient`), Vignette, Organic Film Grain, and Print/Super-Res intent.
- **Consequence:** Unknown future JSON keys decode safely with forward-compatible defaults; missing fields fall back to neutral identity values.

#### FR-208: Unified 16-Bit Linear Metal / Core Image Render Graph
`DarkLabRender` processes every `EditRecipe` in a fixed 14-stage 16-bit half-float (`RGBAh`) linear working space (`Extended Linear Display P3` / `Extended Linear sRGB`), properly decoding Apple ProRAW and HDR Gain Maps.
- **Consequence:** Live canvas preview, Apple Photos save-back, and disk export use the exact same render graph with zero UI-only tone approximations.

#### FR-209: History, Snapshots, Live RGB Histogram & Clipping Overlay
Every Develop and AI action pushes an entry onto an unlimited Undo/Redo stack (`Cmd+Z` / `Cmd+Shift+Z`), supports Named Snapshots, renders a live 256-bin RGB histogram, and toggles shadow/highlight clipping overlays (`J`).
- **Consequence:** Undoing an AI Auto-Develop or Batch Tone Match restores the exact prior `EditRecipe`.

#### FR-210: First-Class Organic Film Grain Engine (Signature Feature #6)
Stage 13 of the render pipeline executes a custom Metal shader (`filmGrainKernel`) generating physically-inspired, luminance-weighted multi-octave film grain with controls for `amount`, `size`, `roughness`, `shadowWeight`, `midtoneWeight`, `highlightWeight`, `chromaticity`, and deterministic per-asset `seed`, plus presets (`Portra 400 Fine`, `Tri-X 400`, `Cinestill 800T`, `Natural Camera Sensor`).
- **Consequence:** Grain renders deterministically for a given asset seed, scales naturally across shadows/midtones/highlights, and never clips or bands in 16-bit linear space.

#### FR-211: Selective Copy/Paste Adjustments, Presets & Live Auto-Sync
Users can copy selected parameter groups from one photo and paste onto N selected photos, apply presets with an `Amount (0–100%)` multiplier, and toggle live Auto-Sync across selected photos.
- **Consequence:** Pasting only `Film Grain` or `Color Grading` leaves target photos' `Crop` and `White Balance` untouched.

### 3.3 The 7 On-Device AI Pillars ("Magic Between Read & Save")

#### FR-212: Smart AI Culling — On-Device Quality & Burst Analysis (Signature Feature #1)
`DarkLabAI` extracts per-photo quality metrics on-device using Apple Vision: eye openness/blink (`VNDetectFaceLandmarksRequest`), smile/expression score, subject/eye acutance sharpness, exposure/clipping health, saliency framing score, and `VNFeaturePrintObservation` embeddings for burst/near-duplicate grouping.
- **Consequence:** Blurry or closed-eye frames receive deterministic defect penalties and burst groups cluster visually similar consecutive shots.

#### FR-213: Smart AI Culling — Instant Re-Rank & Photos Actions
Users adjust priority weights (`Sharpness`, `Eyes Open`, `Smile`, `Exposure`, `Composition`) to re-rank photos, auto-select Best-of-Burst winners, toggle Keep/Maybe/Reject marks, and execute 1-click sync of Picks to Apple Photos Favorites or a new Album (`"DarkLab Selects — <Name>"`), with optional Trash Rejects behind explicit confirmation.
- **Consequence:** Syncing Picks updates Apple Photos Favorites/Album cleanly without altering image pixels.

#### FR-214: Persistent Local SQLite Analysis Cache
`AnalysisCacheStore` caches extracted Vision metrics, feature prints, and scene classifications in a disposable local SQLite database keyed by `assetIdentifier + modificationDate`.
- **Consequence:** Re-ranking 500+ cached photos on slider changes completes in `<50 ms` without re-decoding originals.

#### FR-215: On-Device AI Auto-Develop (Signature Feature #2)
`DarkLabAI` classifies scenes (`Portrait`, `Group`, `Landscape`, `Golden Hour`, `Indoor/Low-Light`, `Food`, `Architecture`, `Backlit`) and generates editable `EditRecipe` sliders plus automatic Subject, Sky, and Background semantic masks (`VNGenerateForegroundInstanceMaskRequest`).
- **Consequence:** After clicking `AI Auto-Develop`, every generated slider and mask is visible and immediately editable by the user.

#### FR-216: "De-Smartphone" Natural Camera Calibration & Batch Auto-Develop
AI Auto-Develop includes a `Natural Camera` ("De-Smartphone") calibration mode that softens iPhone Smart HDR/Deep Fusion oversharpening, restores natural highlight/shadow rolloff, and applies subtle backlit subject relighting, executable across 1 or N selected photos in 1 click.
- **Consequence:** Batch AI Auto-Develop processes each photo on its own pixels and commits one atomic history step per photo.

#### FR-217: Semantic Target-Aware Batch Tone Matching (Signature Feature #3)
Users select a Reference (Hero) photo and N target photos, choose a Match Anchor (`Skin Tones`, `Global Exposure & WB`, `Sky & Foliage`, or `Custom Sampled Region`), and DarkLab solves per-photo editable `temp`, `tint`, `exposure`, `highlights`, `shadows`, and targeted HSL adjustments in OKLab/CIELAB space.
- **Consequence:** Matching `Skin Tones` uses Vision face/skin segmentation so varying background colors do not skew skin hue/luminance parity.

#### FR-218: Live Batch Tone Match Preview & Fine-Tuning
A Series Comparison Strip displays Reference vs. Targets live with a global `Match Strength (0–100%)` slider and per-photo manual fine-tuning before committing.
- **Consequence:** Adjusting `Match Strength` interpolates between each photo's prior recipe and the solved matched recipe smoothly at 60fps.

#### FR-219: Natural-Bounds Tone Match Guardrails
`ToneMatchSolver` clamps extreme WB/EV deltas to natural bounds and flags incompatible lighting subsets (e.g., daylight reference vs. neon night target) with a non-blocking warning instead of producing clipped color artifacts.
- **Consequence:** Extreme mismatched subsets never produce out-of-range `EditRecipe` values or NaN pixels.

#### FR-220: Cohesive Batch Style & Look Matching (Signature Feature #4)
Users can apply curated film/editorial looks (`Vintage Warm Film`, `Portra Pastel`, `Kodak Gold`, `Classic Chrome`, `Nordic Matte`, `Editorial B&W`, `Cinematic`) OR **Match Reference Photo Style**, extracting tonal curve, split-toning, matte black lift, contrast, and film grain signature from any user-chosen reference photo.
- **Consequence:** Reference style extraction outputs a serializable `EditRecipe` style template rather than an opaque LUT blob.

#### FR-221: Normalize-Then-Stylize Pipeline
Batch Style Matching first normalizes per-photo exposure and white balance, then applies the unified style grade across the series.
- **Consequence:** Photos shot under mixed indoor/outdoor or cloudy/sunny light receive consistent visual mood without exposure drift.

#### FR-222: Style Intensity & Protect Skin Tones Guard
Batch Style Matching provides a `Style Intensity (0–100%)` slider, a `Protect Skin Tones` toggle (using Vision skin masks to shield faces from heavy vintage color casts), and a Series Grid live preview.
- **Consequence:** With `Protect Skin Tones` enabled, face regions retain natural skin hue even under strong stylized color grades.

#### FR-223: Uniform Aspect-Ratio Smart AI Batch Crop (Signature Feature #5)
Users select N photos, pick one target Aspect Ratio (`4:5`, `3:2 A4/A3`, `1:1`, `16:9`, `5:4`, or Custom) and Composition Rule (`Highlight Main Subject`, `Rule of Thirds`, `Center Hero`, `Portrait Headroom`, `Horizon Thirds`).
- **Consequence:** Every photo in the batch receives a normalized `cropRect` matching the exact target aspect ratio.

#### FR-224: Zero-Face-Clipping & Horizon-Inscribed Crop Solver
`SmartCropSolver` combines Vision attention/object saliency, face/eye-line/group bounding boxes, and `VNDetectHorizonRequest` angles to compute the optimal crop that guarantees zero face/head clipping and zero black rotation corners.
- **Consequence:** Group portraits and tilted landscapes always produce valid `[0, 1]` inscribed crop rectangles containing all detected faces.

#### FR-225: Interactive Batch Crop Review Strip
Users inspect all auto-cropped thumbnails side by side and can click to switch primary subject focus or drag-nudge individual crops before saving.
- **Consequence:** Nudging one photo updates only that photo's `cropRect` without re-solving the rest of the batch.

#### FR-226: On-Device AI Super Resolution & De-Smartphone Sharpening (Signature Feature #7)
`DarkLabAI` executes tiled CoreML Super Resolution (2x / 4x on Apple Neural Engine & Metal GPU using 512×512 overlapping tiles with Hann-window blending) alongside De-Smartphone halo/watercolor artifact cleanup.
- **Consequence:** Upscaled A4/A3 renders exhibit zero visible tile seams and stay within memory limits.

#### FR-227: A4 / A3 Print Readiness Engine
Users choose print targets (`A4 300 DPI — 2480×3508`, `A3 300 DPI — 3508×4961`, `A2 300 DPI`, `10×15 cm`, Custom cm/in @ DPI), view a live **Print Quality Readiness Meter** (effective DPI post-crop + automatic 2x/4x AI upscale recommendation), select `Matte` or `Glossy` output sharpening, and optionally pair subtle organic film grain for authentic camera-like prints.
- **Consequence:** Cropping tightly updates effective DPI immediately and recommends 2x or 4x AI Super Resolution whenever effective DPI drops below 300.

#### FR-228: 1:1 Split Loupe, ICC Color-Managed Export & Full-Res Save-Back
Users inspect Original vs. AI Super-Res + Print Simulation in a 1:1 Split Loupe and export with embedded ICC profiles (`Display P3`, `sRGB`, `Adobe RGB`) or save the enhanced full-resolution result back to Apple Photos.
- **Consequence:** Exported files carry the exact chosen ICC profile and pixel dimensions matching the selected print target.

#### FR-229: On-Demand CoreML Model Pack Manager
Lightweight core models ship in-app while optional high-capacity Super Resolution / restoration `.mlpackage` bundles download on-demand with SHA-256 verification, disk-space reporting, and removal support.
- **Consequence:** Corrupted or mismatched SHA-256 downloads are rejected atomically before activation; once installed, all AI inference runs 100% offline.

#### FR-230: Native macOS Packaging, CI & Legacy v1 Archival
DarkLab v2 ships as a signed macOS `.dmg` (macOS 15+ Apple Silicon, PhotoKit `Info.plist` usage descriptions), runs `swift test` / `xcodebuild` on `macos-15` CI, and archives v1 Python code cleanly into `legacy-v1/` during Story V2-1.1.
- **Consequence:** Clean separation of v2 Swift workspace and archived v1 code with green macOS CI on every PR.

## 4. Non-Functional Requirements (`NFR-201` – `NFR-208`)

- **NFR-201 (60fps Interactive Preview):** Develop slider drags and film grain adjustments render at ≥60fps on Apple Silicon Macs (`M1` or newer).
- **NFR-202 (Instant Culling Re-Rank):** Re-scoring 500+ cached photos on weight slider changes completes in `<50 ms`.
- **NFR-203 (Bounded Super-Res Memory):** 4x tiled CoreML Super Resolution for A3 output stays under `1.5 GB` peak RAM.
- **NFR-204 (100% Offline AI & Edit Privacy):** Zero network sockets opened during browsing, culling, editing, AI processing, or saving back (only explicit Model Pack downloads and GitHub Release auto-update checks use network).
- **NFR-205 (Immutable Originals):** Neither Apple Photos originals nor local folder originals are ever overwritten or corrupted.
- **NFR-206 (Test Coverage & Determinism):** All `DarkLabCore`, `DarkLabRender`, `DarkLabAI`, and `DarkLabPhotos` domain logic targets `>=95%` line coverage with deterministic positive and negative unit tests (no timing-sensitive assertions).
- **NFR-207 (Code Discipline):** Swift 6 strict concurrency (`Sendable`), ≤10-line functions, one task per function, no nested classes/functions, no docstrings or long comments.
- **NFR-208 (Shared Apple-Ecosystem Core):** `DarkLabCore`, `DarkLabRender`, `DarkLabAI`, and `DarkLabPhotos` contain zero macOS-only `AppKit` dependencies so future iPadOS/iOS targets compile against them directly.
