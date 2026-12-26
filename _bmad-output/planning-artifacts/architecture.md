---
workflowType: architecture
project_name: DarkLab
user_name: Ferenc
date: 2026-12-25
status: final
supersedes: v1 Python/PyQt6 Architecture (2026-10-10, preserved at tag v1.0.33)
inputDocuments:
  - _bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/prd.md
  - _bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/addendum.md
---

# DarkLab v2 Architecture Decision Document

This document defines the binding architecture for **DarkLab v2** (Native Apple Photos & On-Device AI Photo Studio). The superseded v1 Python/PyQt6 catalog architecture remains preserved in git history at tag `v1.0.33` and is archived into `legacy-v1/` in Story `V2-1.1`.

## Decisions

### ADR-201 — Native Apple Ecosystem Stack (Swift 6 + SwiftUI + Metal / Core Image + PhotoKit + CoreML)
DarkLab v2 targets **macOS 15 Sequoia+** first using Swift 6 (strict concurrency), SwiftUI, Metal + Core Image, PhotoKit, Vision, and CoreML. All domain, render, AI, and Photos integration code lives in shared Swift Packages so a future `Apps/DarkLabIOS` target (iPadOS/iOS) reuses 90%+ of the codebase without rewriting business logic.

### ADR-202 — Multi-Package Modular Layout
```text
Packages/
  DarkLabCore/      # Pure Swift: EditRecipe, History, Presets, PrintMath, ToneMatchSolver, StyleTransfer, SmartCropSolver, CullScorer (ZERO SwiftUI/AppKit/PhotoKit)
  DarkLabRender/    # Metal shaders (.metal) + Core Image 16-bit RGBAh 14-stage pipeline, Film Grain kernel, Histogram, Export/Print renderer
  DarkLabAI/        # Vision + CoreML ANE/Metal: CullAnalyzer, SemanticMasks, SceneAutoDevelop, SkinSegmenter, TiledSuperRes, ModelPackManager
  DarkLabPhotos/    # PhotoKit adapter (PHPhotoLibrary, PHContentEditingInput/Output, PHAdjustmentData) + LocalFolderSource + SQLite AnalysisCache
Apps/
  DarkLabMac/       # macOS 15+ SwiftUI app shell + Metal canvas NSViewRepresentable + Photos Editing Extension target
  DarkLabIOS/       # Future iPadOS/iOS app shell (reuses all 4 Packages)
legacy-v1/          # Archived Python/PyQt6 v1 codebase (moved in Story V2-1.1)
```
Dependency direction: `Apps/DarkLabMac` → `DarkLabPhotos`, `DarkLabAI`, `DarkLabRender`, `DarkLabCore`. `DarkLabCore` has zero UI, PhotoKit, or Apple-framework rendering imports and runs `swift test` headlessly.

### ADR-203 — Non-Destructive Apple Photos Round-Trip (`PhotoKit`) & Optional Local Folder Mode
- Apple Photos editing uses `PHContentEditingInput` and `PHContentEditingOutput` with `PHAdjustmentData(formatIdentifier: "com.tenprintsoftware.darklab.recipe", formatVersion: "2.0", data: jsonData)`.
- Originals inside Apple Photos are never modified; Apple Photos' "Revert to Original" always works.
- External edits detected via `canHandleAdjustmentData` returning `false` on non-nil `adjustmentData` surface an explicit user choice before overwriting.
- Optional Local Folder mode uses macOS Security-Scoped Bookmarks and stores `.darklab-edit.json` sidecars beside immutable originals (`NFR-205`).

### ADR-204 — Unified 14-Stage 16-Bit Linear Metal / Core Image Render Graph (`RGBAh`)
`DarkLabRender` executes a single deterministic 14-stage render graph in `Extended Linear Display P3` (`kCIFormatRGBAh`), shared identically by the 60fps Metal canvas, Apple Photos save-back, and disk/print export (`FR-208`).

### ADR-205 — 100% On-Device AI & SHA-256 Verified Model Pack Manager
All AI features (Smart Culling, AI Auto-Develop, Semantic Masks, Skin-Tone Matching, Style Matching, Smart AI Crop, Tiled Super Resolution) run locally on-device via Apple Vision, CoreML (Apple Neural Engine), and Metal (`NFR-204`). Lightweight core models ship in-app; optional high-capacity `.mlpackage` bundles download on-demand via `ModelPackManager` with strict SHA-256 verification before activation.

### ADR-206 — Normalize-Then-Stylize & Semantic Target-Aware Batch Engine
Batch Tone Matching operates in OKLab/CIELAB space inside semantic masks (`Skin Tones`, `Sky & Foliage`, `Global`, `Custom`) and emits editable `EditRecipe` deltas with natural-bounds guardrails (`FR-217`–`FR-219`). Batch Style Matching runs a two-phase Normalize-Then-Stylize pipeline with optional Vision skin-mask protection (`FR-220`–`FR-222`).

### ADR-207 — First-Class Organic Film Grain Metal Shader
Stage 13 executes `filmGrainKernel` in `DarkLabRender` (`.metal`), producing luminance-weighted (`shadowWeight`, `midtoneWeight`, `highlightWeight`), multi-octave procedural grain with `amount`, `size`, `roughness`, `chromaticity`, and deterministic per-asset `seed` (`FR-210`).

### ADR-208 — Tiled CoreML Super Resolution & A4/A3 Print Readiness
`TiledSuperResEngine` processes `512×512` tiles with `64 px` overlap and 2D Hann-window blending to cap peak memory `< 1.5 GB` (`NFR-203`). `PrintMath` computes post-crop effective DPI for A4/A3/A2/10×15cm targets and recommends 2x/4x upscaling when effective DPI `< 300` (`FR-226`–`FR-228`).

### ADR-209 — Disposable Local SQLite Analysis & Thumbnail Cache
`AnalysisCacheStore` caches Vision metrics, feature prints, and scene classifications in Application Support SQLite keyed by `assetIdentifier + modificationDate` so re-ranking 500+ photos runs in `< 50 ms` (`FR-214`, `NFR-202`).

### ADR-210 — Legacy v1 Archival Policy
Existing Python/PyQt6 code stays intact during the planning PR so CI stays green; Story `V2-1.1` moves v1 files cleanly into `legacy-v1/` and switches CI to `swift test` + `xcodebuild` on `macos-15`.

### ADR-211 — Cost-Effective Implementation Blueprint Standard
Every Story ticket specifies exact Swift file paths, protocol/struct/function signatures (≤10 lines per function, Swift 6 `Sendable`), `EditRecipe`/SQLite keys, and deterministic unit tests (`>= 95%` line coverage) so cost-effective coding models can implement each slice in a single pass.

### ADR-212 — Shared `DarkLabTether` Swift Package (`macOS 15+` & `iOS 18+`)
Tethering wire framing (`DLT1`), Bonjour/Network.framework transport (`_darklab-tether._tcp`), 1/3-stop photographic stop tables, exposure solver, capability/settings validation, coordinate mapping, and connection state machine live in `Packages/DarkLabTether` with zero UIKit/AppKit/SwiftUI/PhotoKit dependencies and `>= 95%` deterministic unit test coverage.

### ADR-213 — Native `Apps/DarkLabTetherIOS` Companion App & Continuity Fallback
Full iPhone sensor control (48 MP, ProRAW, multi-lens, tap-to-focus, manual ISO/shutter/WB, Portrait depth) runs in `Apps/DarkLabTetherIOS` (`DarkLabTetherIOS.xcodeproj` with `CODE_SIGN_STYLE = Automatic` for free Personal Team USB sideloading). `Apps/DarkLabMac` also provides Continuity Camera (`AVCaptureSession`) preview fallback and a deterministic `MockTetherCamera` simulator.

### ADR-214 — 1/3-Stop Photographic Exposure Engine (`P/S/ISO/M`) & Portrait Mode
`ExposureStopTables` + `ExposureSolver` implement standard 1/3-stop shutter (`1/8000`..`1"`), ISO (`50..3200`), EV (`-3.0..+3.0`), and simulated Portrait aperture (`f/1.4..f/16`) controls. Portrait Mode uses `AVDepthData` + `AVPortraitEffectsMatte` + `CIDepthBlurEffect`, automatically coercing ProRAW/RAW to HEIF and restricting to depth-capable lenses.

### ADR-215 — iPhone-First Apple Photos Save with Instant Quick Review & iCloud Auto-Link
Default `.iPhoneApplePhotos` mode saves full-res assets directly on-device via `PHPhotoLibrary`, streams a `< 500 ms` Quick Review JPEG to Mac, and auto-links iCloud-synced `PHAsset`s via `PHPhotoLibraryChangeObserver` without duplication. `.macApplePhotosDirect` transfers full files over USB-C/Wi-Fi for offline shoots.

### ADR-216 — Develop Canvas Viewport, Interactive Crop & Eyedropper Architecture
`CanvasViewportMath` (in `DarkLabCore`, pure math) owns zoom clamping (`0.25...4.0`), pan bounds, view-to-normalized coordinate mapping, and aspect-locked crop handle resizing. `DevelopCanvasContainerView` wraps `MetalCanvasView` with SwiftUI gestures, `CropOverlayView`, and `PixelColorSampler` + `WhiteBalanceSampler` (`FR-401..FR-403`).

### ADR-217 — Monotone Spline Tone Curve, Color Wheels & 8-Band HSL Mixer
`SplineCurveEvaluator` (Fritsch-Carlson cubic Hermite) drives `ToneCurveStage`'s cached 17×17×17 `CIColorCubeWithColorSpace` across `RGB`, `R`, `G`, and `B` channels alongside parametric sliders. `ToneCurveEditorView`, `ColorWheelControlView`, and the 8-band HSL selector keep all inspector controls inside `282 pt` (`310 pt` container) (`FR-404..FR-406`).

### ADR-218 — Expanded Semantic/Brush Masks, Zone Grain & Portrait Depth
`MaskCompositeStage` supports `.subject`, `.sky`, `.background`, `.skin`, `.linearGradient`, `.radialGradient`, and `.brush` (rasterized `MaskBrushStroke`s) with per-mask WB/tone/clarity/dehaze and red overlay preview (`O`). `PortraitDepthStage` applies `CIDepthBlurEffect` (`f/1.4–f/16.0`) using embedded auxiliary disparity right after `GeometryStage` (`FR-407..FR-408`, `FR-412`).

### ADR-219 — User Presets, History/Snapshots, Batch Save & Photos Extension
`UserPresetStore` persists JSON presets in `Application Support/DarkLab/presets.json` with live `RecipeSync.blend` (`0–100%`). `BatchSaveSheet` drives `BatchSaveCoordinator` + `SidecarRecipeStore`. `ModelPacksSheet` wraps `ModelPackManager`, and `DarkLabPhotosExtension` implements `PHContentEditingController` (`FR-409..FR-414`).

### ADR-220 — Two-Tier Persistent Edit History & Non-Destructive Save Modes
`AssetEditDocument` wraps `(recipe, EditHistoryStack, [EditSnapshot], updatedAt)` with backward-compatible `RecipeCodec.decodeDocument` fallback for legacy `EditRecipe` JSON. `EditHistoryStore` (SQLite3 WAL in `Application Support/DarkLab/edit-history.sqlite`) auto-saves every committed step locally in `< 5 ms`, while `SidecarRecipeStore` and `AdjustmentDataCodec` (`<= 512 KB` trimmed) embed the full document alongside non-destructive originals. `SaveOptionsSheet` lets users choose `SaveExecutionMode.updateNonDestructive` vs `.saveAsNewCopy` without ever overwriting original image bytes (`FR-420..FR-425`).

### ADR-221 — Phase-on-Phase Sequential AI/Tool Pipeline & Unbounded Local Linear Action History
Every AI analyzer, Tone/Style Match, Smart Crop, Preset, Semantic Mask, and WB Eyedropper evaluates the **rendered output of the preceding phase** (`loadCurrentRenderedCGImage` / `renderedCI`) and composes incremental deltas onto the current `EditRecipe` while preserving prior geometry, depth, masks, and untouched groups (`FR-426..FR-428`). Continuous UI gestures preview via `previewRecipe` and commit once on release via `commitRecipeAction` with `EditActionKind` and value `detail` (`FR-429..FR-430`). Full unbounded linear step history lives inside DarkLab (`EditHistoryStore` + `.darklab-edit.json`), while Apple Photos stores the latest rendered edit state and `PHAdjustmentData` envelope (`FR-431..FR-432`).

### ADR-222 — Per-Block Develop Toggles, Reversible Preset Layer & Aspect-Preserving Metal Resize
Every Develop adjustment block (`DevelopSection`, 13 blocks) is governed by backward-compatible `SectionToggles` (`portraitDepth.isEnabled` for Portrait Depth) in `EditRecipe` (`FR-433`). `RenderPipeline.render` bypasses disabled stages non-destructively while keeping slider values intact, and `AppliedPresetState` (`PresetLayerValues` base/target) enables reversible Presets on/off toggling (`FR-434..FR-437`). `DarkLabMTKView` (`autoResizeDrawable = false`, `enableSetNeedsDisplay = true`) synchronizes `drawableSize` via `CanvasViewportMath.pixelDrawableSize` and transforms images against actual `drawable.texture` dimensions via `CanvasViewportMath.renderTransform` so window resizing never distorts image aspect ratio (`FR-438..FR-439`).

### ADR-223 — Original-Based Idempotent AI Auto-Develop Preserving Non-AI Parameters
`AIAutoDevelopSolver.solve`, `solveWhiteBalance`, and `solveBasicTone` evaluate unedited `Original` pixels (`loadCGImage`, backed by `PHImageRequestOptionsVersion.unadjusted` for PhotoKit assets) and compute canonical absolute `WhiteBalanceSettings` and/or `ToneSettings` idempotently while preserving every AI-independent parameter (`geometry`, `portraitDepth`, `presence`, `toneCurve`, `hsl`, `colorGrading`, `filmGrain`, `masks`, `detail`, `vignette`, `printIntent`, `appliedPreset`, and non-AI `enabledSections`) bit-for-bit (`FR-440..FR-442`). `ADR-221` phase-on-phase evaluation remains active for `Tone Match`, `Style Match`, `Smart Crop`, `Presets`, and `WB Eyedropper`.

### ADR-224 — Calibrated Independent-Clump Silver-Halide Film Grain & Preset Scale
`filmGrainKernel` (`MetalKernelLibrary.swift`) and `FilmGrainStage` CPU fallback use an independent 4th clump field (`nClump`), roughness-shaped 3-octave weights, resolution-aware crystal period `mix(0.95, 3.8, size) * resScale` (`min 0.55`), zero-luminance-drift color dye clouds (`dyeChroma = dye - luma`), and balanced geometric-midpoint strength `amount * (0.30 + 0.12 * roughness) * env` with smooth `0.06 / 0.92` rolloff, paired with `FilmGrainPreset` defaults (`0.24 / 0.42 / 0.56 / 0.70`) (`FR-443..FR-445`, tuned in `v2.5.3`).

### ADR-225 — Standalone Straighten Stage, Reference-Line Leveling & Decoupled Crop Toggle
`DevelopSection.straighten`, `SectionToggles.straighten`, `EditActionKind.straighten`, and `RecipeGroup.straighten` decouple Straighten from `Crop & Geometry` while preserving `GeometrySettings.straightenAngle` for full JSON/sidecar backward compatibility (`FR-446`). `GeometryStage.apply(_:geometry:applyStraighten:applyCropAndTransform:)` and `RenderPipeline.render` execute Straighten and Crop/Transform independently using `StraightenMath.inscribedScale` (`FR-447`, `FR-448`), `HorizonStraightenDetector` provides Vision `VNDetectHorizonRequest` auto-leveling (`FR-449`), and `StraightenOverlayView` + `InspectorView.straightenCard` deliver dedicated spirit-level grid, reference-line drag leveling, HUD, toolbar toggle, and `L` shortcut (`FR-450`, `FR-451`).
