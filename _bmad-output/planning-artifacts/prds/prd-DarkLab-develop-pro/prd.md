# PRD — DarkLab v2.2: Complete Develop Studio Pro

**Product:** DarkLab (macOS 15+ native Swift 6 / Metal / Core Image / PhotoKit / Vision)  
**Baseline:** `prd-DarkLab-v2-apple-photos-ai` (`v2.1.4`)  
**Scope:** Complete all remaining non-destructive Develop Studio capabilities across canvas interaction, color grading, local masking, workflow management, Portrait Depth, CoreML model packs, and the Apple Photos Editing Extension.

---

## Functional Requirements

### Block 1 — Canvas Interaction, Crop & Essential Develop Tools
- **FR-401 (Interactive Canvas Crop, Straighten & Perspective):**
  - `GeometrySettings` supports `cropRect`, `straightenAngle` (`-45°...45°`), `rotation90` (`0/90/180/270`), `flipHorizontal`, `flipVertical`, `verticalPerspective` (`-1...1`), and `horizontalPerspective` (`-1...1`) with backward-compatible `Codable` defaults.
  - `GeometryStage` applies 90° rotation, flips, `CIPerspectiveTransform`, and auto-inscribed straighten scaling (no black corner triangles when `cropRect == .full`).
  - `CropOverlayView` renders a rule-of-thirds grid, dark outer matte, and 8-handle + interior move drag controls over the uncropped frame.
- **FR-402 (Free Zoom & Pan):**
  - `MetalCanvasView` supports Fit-to-Window and free zoom (`25%...400%`) with clamped pan offset, pinch-to-zoom (`MagnificationGesture`), double-click Fit ↔ 100% toggle, and floating zoom pill (`- / Fit / 100% / 200% / +`).
- **FR-403 (White Balance Eyedropper, Clipping Overlay & Before/After):**
  - `WhiteBalanceSampler` computes Temp/Tint corrections from a sampled sRGB neutral point on the canvas (`W`).
  - `ClippingOverlayStage` highlights crushed shadows (`max(rgb) <= 0.015`) in blue and clipped highlights (`max(rgb) >= 0.992`) in red when `showClipping` (`J`) is toggled.
  - Toolbar & `\` shortcut support Before/After comparison.

### Block 2 — Precision Color & Tone
- **FR-404 (Interactive Spline Tone Curve):**
  - `SplineCurveEvaluator` implements Fritsch-Carlson monotone cubic Hermite interpolation for `RGB`, `Red`, `Green`, and `Blue` channels.
  - `ToneCurveStage` combines parametric sliders (`shadowsLift`, `darks`, `lights`, `highlightsLift`) with the 4 channel spline LUTs via a cached 17×17×17 `CIColorCubeWithColorSpace`.
  - `ToneCurveEditorView` displays the luminance histogram silhouette, interactive channel curve, point add/drag/double-click remove, and per-channel reset.
- **FR-405 (4-Way Color Grading Wheels):**
  - `ColorWheelControlView` provides an interactive circular HSV wheel for `Shadows`, `Midtones`, `Highlights`, and `Global`, plus `Luminance`, `Blending`, and `Balance` controls.
- **FR-406 (Full 8-Band HSL Color Mixer):**
  - Expose all 8 color bands (`Red`, `Orange`, `Yellow`, `Green`, `Aqua`, `Blue`, `Purple`, `Magenta`) with Hue/Saturation/Luminance sliders, active selection ring, and per-band edited indicators.

### Block 3 — Local Masks, Grain, Detail & Workflow
- **FR-407 (Expanded Local & Semantic Masks):**
  - Support `+ Subject`, `+ Sky`, `+ Background`, `+ Skin`, `+ Radial`, `+ Linear`, and `+ Brush`.
  - Support per-mask `Temp`, `Tint`, `Exposure`, `Contrast`, `Highlights`, `Shadows`, `Saturation`, `Clarity`, `Dehaze`, `Opacity`, `Feather`, `Invert`, red mask overlay (`O`), and interactive canvas handles/brush painting.
- **FR-408 (Film Grain Zone Weights & Detail Color NR):**
  - `FilmGrainStage` modulates grain intensity by `shadowWeight`, `midtoneWeight`, and `highlightWeight`.
  - `DetailStage` applies chroma noise smoothing weighted by `colorNR` via `CIColorBlendMode`.
- **FR-409 (User Presets & Amount Slider):**
  - `UserPresetStore` persists custom presets in `Application Support/DarkLab/presets.json` alongside curated built-in presets, with a live `0–100%` `Amount` slider powered by `RecipeSync.blend`.
- **FR-410 (Selective Copy/Paste, History List & Named Snapshots):**
  - `SelectivePasteSheet` lets users choose which `RecipeGroup`s to paste.
  - Inspector exposes a clickable `EditHistoryStack` list and named `EditSnapshot` creation/restore/delete.
- **FR-411 (Batch Save Back to Apple Photos / Sidecar):**
  - Toolbar `Save All` opens `BatchSaveSheet` and runs `BatchSaveCoordinator` / `SidecarRecipeStore` across all modified assets with progress HUD and summary.

### Block 4 — Ecosystem & Depth
- **FR-412 (Post-Capture Portrait Depth):**
  - `EditRecipe.portraitDepth` + `PortraitDepthStage` apply `CIDepthBlurEffect` (`f/1.4–f/16.0`) using embedded auxiliary disparity (or radial optical fallback).
- **FR-413 (On-Device CoreML Model Pack Manager UI):**
  - `ModelPacksSheet` lists `ModelPackCatalog.available`, status, SHA-256 verification, import `.mlpackage…`, and remove.
- **FR-414 (macOS Apple Photos Editing Extension):**
  - `DarkLabPhotosExtension` implements `PHContentEditingController` (`canHandle`, load adjustment recipe, render JPEG + `PHAdjustmentData` commit) with unit tests (`#216`).

---

## Non-Functional Requirements
- **NFR-401:** Swift 6 `Sendable` strictness and Xcode 16.4 (`macos-15`) CI compatibility (never pass `CIImage` across `Task.detached`).
- **NFR-402:** All `InspectorView` controls fit cleanly inside `310 pt` width (`282 pt` inner stack) with zero horizontal clipping on macOS 26 Liquid Glass.
- **NFR-403:** All new `EditRecipe` / `GeometrySettings` / `LocalMask` fields decode backward-compatibly via `decodeIfPresent`.
- **NFR-404:** `>= 95%` deterministic unit test coverage across new Core, Render, Mac, and Extension logic.
