# Changelog

## 2.9.0 - 2026-12-27

- **AI Photo Culling for Selected Photos with Strict & Permissive Modes (`FR-463`–`FR-466`, `ADR-231`):**
  - Added `CullStrictnessMode` (`.strict`, `.permissive`), `CullDefectFlag` taxonomy, `CullPolicyThresholds`, `CullDefectEvaluator`, and `CullSummary` in `DarkLabCore`.
  - **Strict Mode:** Filters out every photo with quality defects (blur, closed eyes, under/overexposure, low contrast, poor framing, poor face quality, low composite score) or non-winning duplicates; rejects all members of a similarity group if none pass strict quality.
  - **Permissive Mode:** Keeps usable photos with minor/borderline warnings (rejecting only severely unusable outliers) while **strictly keeping only the single best photo per identical/near-identical similarity group**.
  - Upgraded `BurstGrouper.groupSimilar` for time-independent duplicate clustering and `CullMetricExtractor` (`DarkLabAI`) with `VNDetectFaceCaptureQualityRequest`, histogram clipping/contrast metrics, 128-bin pooled `VNGenerateImageFeaturePrintRequest` embeddings, and 64-dim 4×4 spatial RGBL `visualSignature`.
  - Upgraded `StudioViewModel`, `SmartCullSheet`, `LibraryGridView`, and `Library` menu (`⇧⌘K`) with selected-photos default scope, cached instant `Strict` ↔ `Permissive` re-ranking, live Cull Results Bar (`All` / `Kept` / `Filtered Out`), `BEST` / `KEEP` / `REJECT` badges, and non-destructive selection actions.

## 2.8.0 - 2026-12-27

- **Photomator-Style Floating Histogram HUD Window (`FR-460`–`FR-462`, `ADR-230`):**
  - Replaced the pinned Develop canvas histogram overlay with an independent, borderless, non-activating floating `NSPanel` (`FloatingHistogramPanel` + `FloatingHistogramWindowController`) that floats above Develop, moves freely anywhere across screens without stealing focus, hides when leaving Develop or deactivating the app, and reveals a hover `×` close button plus double-click position reset.
  - Added `FloatingHistogramWindowMath` (`SampledRGB`, `FloatingWindowOrigin`, default top-left canvas anchoring, and multi-monitor `visibleScreenFrames` clamping) in `DarkLabCore`.
  - Lifted live hovered pixel RGB sampling (`hoveredRGB`), visibility (`showHistogramWindow`, default `true`), and saved screen position (`floatingHistogramOrigin`) into `StudioViewModel` with `UserDefaults` persistence.
  - Wired a Develop toolbar `Histogram` toggle and `Develop` menu items (`Show/Hide Histogram Window` with `H` shortcut and `Reset Histogram Position`).

## 2.7.0 - 2026-12-27

- **History Header & Highlight, Resizable Develop Filmstrip, Photos Grid Sizing & Live Apple Photos Sync (`FR-453`, `FR-456`–`FR-459`, `ADR-229`):**
  - Redesigned `ActionHistoryPanelView` with a clean two-row header (no `"History"` wrapping or `"Original"` truncation), warm amber/gold active row highlight, and automatic scroll to `EditHistoryStack.activeEntryId`.
  - Added a draggable resize handle (`56–240 pt`, double-click reset, persisted in `UserDefaults`) above the Develop bottom filmstrip with dynamically scaled 4:3 thumbnails (`DevelopFilmstripMath`).
  - Added Photos grid thumbnail size controls (`-`, slider, `+`, persisted `2–12` columns) and screen-resolution-aware first-launch defaults (`5` columns `< 2560 pt`, `10` columns `>= 2560 pt`) via `LibraryGridLayoutMath`.
  - Wired `PhotoLibraryChangeObserving` (`PHPhotoLibraryChangeObserver`), app-activation refresh, and 15s polling safety net into `StudioViewModel` for live, non-disruptive Apple Photos grid updates.

- **Adobe/Photomator Zoom Parity, Photomator RGB Histogram & Straighten Alignment (`FR-452`, `FR-454`, `FR-455`, `ADR-226`–`ADR-228`):**
  - Updated `CanvasViewportMath` and `StudioViewModel` so `100%` zoom maps 1 original image pixel to 1 physical screen pixel using original logical pixel dimensions and display `backingScale`, added standard zoom stops (`6.25%`–`800%`), and promoted rendering to full-resolution `activeOriginalCI` when zoomed beyond preview scale.
  - Added `HistogramCurveMath` (`DarkLabCore`) and updated `HistogramCalculator` + `HistogramOverlayView` to render Photomator-style RGB curves with shared-peak normalization, neutral gray triple-overlap base, translucent R/G/B fills, stroked contours, and a live `R: G: B:` hovered/mean pixel readout bar.
  - Fixed `StraightenOverlayView` cursor/line vertical offset by binding drag gestures to a named canvas coordinate space and clamping endpoints cleanly via `StraightenMath.clampPoint`.

## 2.6.0 - 2026-12-26

- **Standalone Straighten & Interactive Horizon Level Tool (`FR-446`–`FR-451`, `ADR-225`):**
  - Decoupled Straighten from `Crop & Geometry` via `DevelopSection.straighten`, `SectionToggles.straighten` (backward-compatible JSON decode defaulting to `true`), `EditActionKind.straighten`, and `RecipeGroup.straighten`.
  - Updated `GeometryStage.apply(_:geometry:applyStraighten:applyCropAndTransform:)` and `RenderPipeline.render` so Straighten and Crop/Transform toggle, apply, and reset independently with consistent corner-free inscribed scaling (`StraightenMath.inscribedScale`).
  - Added pure `StraightenMath` in `DarkLabCore` for horizon/vertical reference-line leveling and `HorizonStraightenDetector` in `DarkLabAI` using Vision `VNDetectHorizonRequest` for one-click AI Auto-Level without modifying `cropRect`.
  - Added a dedicated `Straighten` card in `InspectorView` (own on/off switch, `AI` auto-level, `Level Tool`, `-0.5°`/`+0.5°` nudge, independent `Reset`, live `-45°...+45°` Angle slider), Develop toolbar toggle, `L` keyboard shortcut, and interactive canvas `StraightenOverlayView` with spirit-level alignment grid, drag-to-level reference line + live angle badge, and floating Straighten HUD.

## 2.5.3 - 2026-12-26

- **Balanced Organic Film Grain Calibration (`FR-443`–`FR-445`, `ADR-224`):**
  - Re-calibrated `filmGrainKernel` (`MetalKernelLibrary.swift`) and its `FilmGrainStage` CPU fallback to the geometric midpoint between `2.5.1` and `2.5.2` (`grainPeriod` `0.95–3.8 × resScale` with `0.55` floor, unit-scaled `mono` and `dyeChroma`, strength `amount * (0.30 + 0.12 * roughness) * env`) while keeping zero-mean `nClump`, pure-chroma dye clouds, and `0.06 / 0.92` rolloff.
  - Tuned built-in `FilmGrainPreset` defaults (`Natural Camera Sensor` `0.24`, `Portra 400 Fine` `0.42`, `Cinestill 800T` `0.56`, `Tri-X 400 Classic` `0.70`) and locked in both lower and upper std-dev bounds in `DarkLabRenderTests`.

## 2.5.2 - 2026-12-26

- **Calibrated & Stronger Organic Film Grain (`FR-443`–`FR-445`, `ADR-224`):**
  - Upgraded `filmGrainKernel` (`MetalKernelLibrary.swift`) and its CPU fallback (`FilmGrainStage.swift`) with an independent 4th clump field (`nClump`), roughness-shaped 3-octave spectral weights, resolution-aware crystal period (`1.15–4.6 × resScale`, `min 0.65`), smooth `0.06 / 0.92` tonal rolloff, and higher calibrated gain (`0.40 + 0.16 * roughness`) so grain reads clearly across low, mid, and high settings with zero brightness drift.
  - Made color dye clouds pure-chroma (`dyeChroma = (dye - luma) * 1.35`) so `chromaticity` preserves 100% monochrome luminance grain contrast while adding authentic RGB dye separation.
  - Raised calibrated `FilmGrainPreset` defaults (`Natural Camera Sensor` `0.28`, `Portra 400 Fine` `0.46`, `Cinestill 800T` `0.62`, `Tri-X 400 Classic` `0.76`).

## 2.5.1 - 2026-12-26

- **Original-Based Idempotent AI Auto-Develop (`FR-440`–`FR-442`, `ADR-223`):**
  - `runAIAutoDevelopOnSelection`, `runAIWhiteBalanceOnSelection`, and `runAIBasicToneOnSelection` now evaluate `Original` unedited pixels (`loadCGImage`, backed by `PHImageRequestOptionsVersion.unadjusted` for PhotoKit assets) instead of the rendered preview, making repeated AI runs deterministic and immune to prior WB/Tone edits.
  - Refactored `AIAutoDevelopSolver.solve`, `solveWhiteBalance`, and `solveBasicTone` to compute canonical `WhiteBalanceSettings` and/or `ToneSettings` from Original `SceneStats` while preserving every AI-independent parameter (`Crop & Geometry`, `Portrait Depth`, `Presence`, `Tone Curve`, `8-Band HSL`, `Color Grading`, `Film Grain`, `Masks`, `Detail`, `Vignette`, `Print Intent`, `Applied Preset`, and non-AI `enabledSections`) bit-for-bit.

## 2.5.0 - 2026-12-26

- **Per-Block Develop On/Off Toggles (`FR-433`–`FR-437`):**
  - Added backward-compatible `SectionToggles`, `DevelopSection` (13 adjustment blocks), `PresetLayerValues`, and `AppliedPresetState` to `EditRecipe`.
  - Wired compact `.mini` toggle switches into every Develop adjustment card header in `InspectorView` (`Presets`, `Crop & Geometry`, `Portrait Depth`, `White Balance`, `Basic Tone`, `Presence`, `Tone Curve`, `8-Band HSL Mixer`, `Color Grading`, `Organic Film Grain`, `Local & Semantic Masks`, `Detail & De-Smartphone`, `Vignette`), dimming and disabling controls while preserving slider values when toggled off.
  - Updated `RenderPipeline.render` to bypass disabled stages non-destructively across live preview, histogram, AI phases, Apple Photos save-back, and export.
  - Implemented reversible `Presets` toggle via `AppliedPresetState` + `RecipeSync.blendPresetLayer`, tool-mode cleanup on disable, and linear per-action history entries (`Enable <Block>` / `Disable <Block>`).
- **Window-Resize Aspect-Ratio Distortion Fix (`FR-438`–`FR-439`):**
  - Introduced `DarkLabMTKView` (`autoResizeDrawable = false`, `enableSetNeedsDisplay = true`) synchronizing `drawableSize` across `setFrameSize`, `layout`, `viewDidMoveToWindow`, `viewDidChangeBackingProperties`, `viewDidEndLiveResize`, and SwiftUI `updateNSView` size changes.
  - Added `CanvasViewportMath.pixelDrawableSize` and `CanvasViewportMath.renderTransform`, rendering against actual `drawable.texture` dimensions so resizing the window to any aspect ratio never stretches or distorts the displayed photo.

## 2.4.0 - 2026-12-26

- **Sequential Phase-on-Phase Image Processing (`FR-426`–`FR-428`):**
  - All AI and sampling tools (`AI Auto-Develop`, `AI White Balance`, `AI Basic Tone`, `Tone Match`, `Style Match`, `Smart Crop`, `WB Eyedropper`, `Presets`, and `Semantic Masks`) now analyze and build incrementally on the **rendered result of the preceding phase** (`loadCurrentRenderedCGImage` / `renderedCI`) rather than resetting to or evaluating against `Original`.
  - `AIAutoDevelopSolver`, `StyleApplier`, `SmartCropSolver`, and `RecipeSync.applyPreset` compose deltas onto the active `EditRecipe` while preserving prior crop, rotation, perspective, portrait depth, local masks, and untouched tone/color groups.
  - Wired scoped `AI` buttons on White Balance and Basic Tone cards to `runAIWhiteBalanceOnSelection` and `runAIBasicToneOnSelection`.
- **Lightroom-Style Linear Per-Action History & Persistence (`FR-429`–`FR-432`):**
  - Added `EditActionKind` and formatted value `detail` metadata to `HistoryEntry` (with backward-compatible `Codable` decoding).
  - Replaced 250 ms timer-debounced history pushes with exact gesture-boundary recording (`previewRecipe` during drags + single `commitRecipeAction` on release) across all Develop sliders, Color Grading wheels, Tone Curve points/sliders, Crop handles, Preset Amount, and Portrait Focus reticle.
  - Stored unbounded linear action sequences locally in DarkLab (`EditHistoryStore` SQLite WAL + `.darklab-edit.json`), kept Apple Photos synced to the latest non-destructive state, refreshed `activeSession` after PhotoKit commits, and preserved `AssetEditDocument` in `DarkLabPhotosExtension`.
  - Upgraded `ActionHistoryPanelView` with step count badge, formatted `detail` readouts, active/redoable styling, and a quick `Original` jump button.

## 2.3.0 - 2026-12-26

- **Persistent Per-Photo Step-by-Step Edit History & Snapshots:**
  - Added `AssetEditDocument` (`recipe`, `EditHistoryStack`, `[EditSnapshot]`, `updatedAt`) with backward-compatible `RecipeCodec` decoding for legacy sidecar/PhotoKit payloads.
  - Added SQLite3 WAL `EditHistoryStore` (`Application Support/DarkLab/edit-history.sqlite`) + automatic per-step `.darklab-edit.json` sidecar saving on every adjustment, undo/redo/jump, snapshot edit, batch edit, photo switch, and app quit, plus full reconciliation & reload on `openAsset`.
  - Embedded `AssetEditDocument` (auto-trimmed `<= 512 KB`) inside Apple Photos `PHAdjustmentData` on `Save` / `Save All` for iCloud Photos portability.
  - Added `Auto-saved` status indicator in `ActionHistoryPanelView`.
- **Non-Destructive Original Protection & Save Options Dialog:**
  - Original image files are never overwritten. On `Save` / `Cmd+S`, `SaveOptionsSheet` prompts whether to **Update Photo (Non-Destructive)** (reversible Apple Photos / sidecar) or **Save as New Copy** (brand-new Apple Photos asset or `<name>-edited.jpg`), with an optional `"Remember my choice"` setting.
- **Lightroom / Photomator-Grade Organic Silver-Halide Film Grain:**
  - Replaced uniform `CIRandomGenerator` noise with a lazy `CIImageProcessorKernel` + Metal `filmGrainKernel` featuring 3 rotated quintic Gaussian octaves, resolution-aware crystal sizing, organic clumping (`roughness`), subtle color-film dye clouds (`chromaticity`), and perceptual sRGB tonal rolloff.

## 2.2.1 - 2026-12-26

- **Develop Studio UX & Rendering Fixes:**
  - **Color Grading Wheel Direction Fix:** Aligned `ColorWheelControlView` (`ColorWheelMath`) clockwise angles with `SwiftUI.AngularGradient` so Yellow, Green, Cyan, Blue, and Magenta no longer swap vertically.
  - **Visible Film Grain:** Switched `FilmGrainStage` to opaque contrast-boosted `CIOverlayBlendMode` with `1.0x–4.5x` grain size scaling and luminance-zone weights so film grain is clearly visible across the slider range.
  - **Undo / Redo Arrows & Action History Panel:** Added toolbar Undo/Redo arrow buttons and a dedicated left `ActionHistoryPanelView` starting with `Original`, recording every slider/tool change cleanly without debounced drops, and allowing one-click rollback.
  - **Portrait Depth Focus Point:** Added click-to-pick (`Set Focus`) and draggable amber canvas reticle (`PortraitFocusOverlayView`) wired to `CIDepthBlurEffect` `inputFocusRect` and synthetic optical falloff.
  - **WB Eyedropper Native Cursor:** Added `EyedropperCursor` (`CanvasCursorOverlay`) with bottom-left tip hotspot and live RGB sample preview swatch.

## 2.2.0 - 2026-12-26

- **Complete Develop Studio Pro:**
  - **Interactive Canvas Crop, Straighten & Perspective:** Added on-canvas rule-of-thirds crop handles, aspect-ratio locking, auto-inscribed straighten scaling, 90° rotation, H/V flip, and vertical/horizontal perspective (`GeometryStage` + `CropOverlayView`).
  - **Free Zoom & Pan, WB Eyedropper (`W`), Clipping Overlay (`J`) & Before/After (`\`):** Added 25%–400% zoom/pan gestures, double-click Fit ↔ 100%, floating zoom pill, neutral-gray WB eyedropper sampling, and blue/red shadow/highlight clipping overlay.
  - **Interactive Spline Tone Curve, 4-Way Color Grading Wheels & Full 8-Band HSL:** Added Fritsch-Carlson monotone spline `RGB/R/G/B` curve editor, interactive circular HSV color wheels (`Shadows/Midtones/Highlights/Global`), and all 8 HSL color bands (`Red..Magenta`).
  - **Expanded Local & Semantic Masks, Grain Weights & Detail Color NR:** Added `+ Background`, `+ Skin`, `+ Linear`, `+ Brush` painting, invert, red mask overlay (`O`), per-mask WB/Tone/Highlights/Shadows/Clarity/Dehaze, Film Grain shadow/midtone/highlight weights, and chroma `Color NR`.
  - **User Presets (`0–100%` Amount), Selective Copy/Paste, History List & Named Snapshots, Batch Save Back:** Added `UserPresetStore`, live recipe blending, selective paste dialog, clickable history & snapshot chips, and `Save All` batch save HUD.
  - **Portrait Depth in Develop, CoreML Model Pack Manager UI & Apple Photos Editing Extension:** Added post-capture `f/1.4–f/16` depth blur (`CIDepthBlurEffect`), `ModelPacksSheet`, and `DarkLabPhotosExtension` (`PHContentEditingController`).

## 2.1.4 - 2026-12-26

- **Non-Shifting Floating Status Toast:**
  - Replaced inline top status banners in `StudioRootView` and `TetherStudioView` with a floating, auto-dismissing (`3.5 s`) `FloatingStatusToast` overlay capsule so Photos, Develop, and Tether live-view canvases never shrink or jump vertically on actions.
  - Added `testStatusToastDoesNotShiftTetherStudioLayoutHeight` layout stability test.

## 2.1.3 - 2026-12-26

- **Direct QR TCP Pairing (`darklab-tether://`), Camera Scanner Pause & Bonjour Diagnostics:**
  - Registered `darklab-tether` `CFBundleURLTypes` in `DarkLabTetherIOS/Info.plist` and wired `.onOpenURL` + foreground `scenePhase` recovery so scanning the Mac QR code works directly from both the built-in iPhone Camera app and `Scan Mac QR`.
  - Extended `PairingToken` and `TetherServer`/`TetherConnectionChannel` with `ip:port` direct TCP connection + `LocalIPv4Resolver`, allowing `DarkLabMac` (`hostServer`) and `DarkLabTetherIOS` (`directChannel` + manual IP/Port/PIN fallback) to pair even when mDNS/Bonjour discovery is blocked.
  - Added `CameraEngine.pauseForQRScan()` / `resumeAfterQRScan()` so the in-app QR scanner never conflicts with the active back-camera session.

## 2.1.2 - 2026-12-26

- **Tether Inspector Width & iPhone-Only Xcode Target:**
  - Constrained `TetherInspectorView` inner stack to `296 pt` inside `328 pt`, switched `Trigger` to a compact menu picker, and applied `.labelsHidden().controlSize(.small)` across all pickers so neither the left edge nor the live-view canvas clips or overlaps.
  - Added deterministic `NSHostingView` width layout test (`testTetherInspectorFitsWithin328WidthWithoutClipping`).
  - Set `DarkLabTetherIOS` `TARGETED_DEVICE_FAMILY = "1"` (iPhone-only) to avoid iPad simulator defaults and orientation warnings in Xcode.

## 2.1.1 - 2026-12-26

- **Tether Inspector Layout & Continuity Camera UX Fix:**
  - Hid segmented picker labels inside `TetherInspectorView` and clipped both `TetherStudioView` and `TetherInspectorView` panes (`320 pt` inspector) so the right panel never overlaps the live-view canvas.
  - Added explicit preview-only indicator banner, "Try Mock Pro Camera" shortcut, and disabled companion-only controls when using macOS Continuity Camera fallback, while keeping Mac-side Eye AF, Loupe, Focus Peaking, Zebra, Grid, and Shutter active.

## 2.1.0 - 2026-12-25

- **iPhone Tethering Studio, Pro Camera Controls & Portrait Mode:**
  - Added shared `DarkLabTether` Swift package (`macOS 15+` & `iOS 18+`) with `DLT1` binary framing, Bonjour/Network.framework USB-C & Wi-Fi transport (`_darklab-tether._tcp`), QR/6-digit PIN pairing, 1/3-stop photographic tables (`ShutterStopTable`, `ISOStopTable`, `EVStepTable`, `ApertureStopTable`), `ExposureSolver` (`P / S / ISO / M`), `CameraSettingsValidator`, `CoordinateMapper`, and `TetherSessionStateMachine`.
  - Added `Tether` workspace mode to `DarkLabMac` with 30 fps live view canvas, click-to-focus & `Shift+Click` AE split, Vision **Eye AF (`E`)**, `200% / 400%` **Eye-Focus Loupe PIP**, GPU **Focus Peaking** & **Zebra**, composition grids, live gyro horizon level, live RGB histogram, DSLR/MILC viewfinder HUD + `-3..+3 EV` meter, dynamic camera inspector, `Single / 3s / 10s / AEB / Interval` shutter triggers, Continuity Camera fallback, and `Mock iPhone 16 Pro` simulator.
  - Added `Apps/DarkLabTetherIOS` (`DarkLabTetherIOS.xcodeproj` with Personal Team automatic signing) providing full `AVFoundation` sensor control (ProRAW / HEIF / JPEG / RAW, 12 / 24 / 48 MP, multi-lens, `P / S / ISO / M`, Kelvin/Tint WB, Flash/Torch, **Portrait Mode** with `AVDepthData` + `AVPortraitEffectsMatte` + `f/1.4–f/16` `CIDepthBlurEffect`), Tripod Blackout mode, and direct `PHPhotoLibrary` Apple Photos saving with instant Quick Review JPEG & iCloud auto-link.

## 2.0.6 - 2026-12-25

- **Highlight Dynamics & Bright Texture Preservation in AI Auto-Develop:**
  - Updated `BasicToneStage` perceptual tone curve to also run for negative `highlights` and keep the `[0.75, 1.0]` upper-quarter slope un-compressed (`y3` clamped to `0.92` and stepped down by negative `highlights`) while preserving the `y0 = 0.0` black anchor.
  - Added `brightToneRatio` measurement (`bin >= 200`) to `SceneStats` and `SceneStatsExtractor`.
  - Tuned `AIAutoDevelopSolver` with highlight-headroom exposure guarding (`p95Luminance > 0.78`, excluding underexposed/backlit scenes), bright-zone-aware highlight recovery (`-0.18` to `-0.52`), restrained `whites` when highlights are already populated, and zero skin-luminance washout on well-lit portraits.

## 2.0.5 - 2026-12-25

- **Punchy Dynamic Range & Deep Blacks in AI Auto-Develop:**
  - Anchored `BasicToneStage` perceptual tone curve black point at `y0 = 0.0` (never lifting true black into milky grey) and strengthened the perceptual S-curve (`c * 0.13`) while tempering `CIHighlightShadowAdjust` shadow lift (`shadows * 0.72`).
  - Updated `AIAutoDevelopSolver` to stretch `whites` when upper range has headroom (`p95Luminance < 0.90`), anchor `blacks` cleanly when shadows are lifted (`p05Luminance > 0.06`), apply crisp S-curve `contrast` (`0.20–0.28`), keep `clarity` positive (`+0.10` / `+0.16`), and stop attenuating `toneCurve.highlightsLift`.

## 2.0.4 - 2026-12-25

- **Perceptual Tone Pipeline & AI Auto-Develop Shadow Detail Preservation:**
  - Replaced linear `CIColorControls` contrast/brightness in `BasicToneStage`, `PresenceStage`, and `MaskCompositeStage` with perceptual sRGB-space curve / `CILinearToSRGBToneCurve` -> `CISRGBToneCurveToLinear` transforms so dark clothing, hair, and indoor shadows are never crushed below zero.
  - Evaluated `ToneCurveStage` in perceptual sRGB space and switched `FilmGrainStage` from linear `CIOverlayBlendMode` to sRGB `CISoftLightBlendMode` so film grain never darkens shadow tones.
  - Upgraded `SceneStats` and `SceneStatsExtractor` with real `darkToneRatio`, `p05Luminance`, `p95Luminance`, and measured `dynamicRange`, and updated `AIAutoDevelopSolver` to lift shadows/blacks proportionally when dark tones dominate.
  - Constrained `HistogramOverlayView` footer width to `176 px` so the overlay glass panel stays compact in the Develop canvas corner.

## 2.0.3 - 2026-12-25

- **Crisp Retina Photos Grid Thumbnails & Card Containment:**
  - Switched `PhotoLibraryRepository.loadThumbnail` to `PHCachingImageManager` with `.highQualityFormat` + `isNetworkAccessAllowed = true` so grid thumbnails never settle on degraded micro-thumbnails.
  - Bumped grid thumbnail decode target from 260 px to 560 px (2x Retina) in `StudioViewModel.ensureThumbnail`.
  - Contained `LibraryGridView` cards inside `Color.white.opacity(0.05).frame(height: 155).overlay { ... }.clipped()` with `Image(decorative:scale: 2.0).interpolation(.high)` so portrait thumbnails never bleed horizontally.
  - Formatted raw 36-char UUID filenames in `LibraryGridView` as readable `yyyy-MM-dd HH:mm` capture timestamps when `creationDate` is available.

## 2.0.2 - 2026-12-25

- **60fps Develop & Instant Apple Photos Grid Performance Fix:**
  - Pre-rasterized 1440 px interactive preview off the main thread so high-megapixel HEIC/ProRAW images never re-decode from disk on slider drags.
  - Added single-entry 3D LUT caching in `HSLMixerStage` and `ColorGradingStage`, skipped slow bilateral `CINoiseReduction` during interactive preview dragging, and downscaled async `HistogramCalculator` to 128 px with 120 ms debouncing.
  - Guarded `MetalCanvasView` to redraw only when `(renderRevision, showBeforeAfter, splitPosition, zoomActualSize)` changes, and debounced `EditHistoryStack` pushes (`250 ms`) during continuous drags.
  - Moved `PhotoLibraryRepository` fetches off `@MainActor` with `fetchLimit = 250`, removed expensive per-asset `PHAssetResource.assetResources` XPC calls, switched grid thumbnails to lazy on-demand `.fastFormat` loading, and converted Develop filmstrip to `LazyHStack`.

## 2.0.1 - 2026-12-25

- **Real-Time Develop Canvas & AI Auto-Develop Fixes:**
  - Fixed `MetalCanvasView` (`MTKView`) not redrawing synchronously on slider changes (`renderRevision` tracking + direct `draw()` on `updateNSView` and resize).
  - Fixed `AI Auto-Develop`, `Style Match`, and `Smart Crop` targeting in Develop mode after filmstrip switching (`targetAssetsForAI` + in-memory `activePreviewCI` fast path, avoiding redundant `PHImageManager` calls).
  - Added 1920 px interactive preview downscaling for 60fps Develop performance on high-megapixel photos, EXIF orientation support (`applyOrientationProperty`), `PresenceStage` Dehaze, positive `Highlights` curve, live Vision semantic mask resolution + per-mask sliders, and immediate `SmartCullSheet` weight re-ranking.

## 2.0.0 - 2026-12-25

- **DarkLab v2 Native Apple-Ecosystem Studio (Swift 6 + SwiftUI + Metal / Core Image + PhotoKit + CoreML / Vision):**
  - Native Apple Photos round-trip (`PhotoKit` `PHContentEditingInput` / `PHContentEditingOutput` + `PHAdjustmentData` v2.0) and optional local folder mode with `.darklab-edit.json` sidecars.
  - 16-bit linear `RGBAh` render pipeline with White Balance, Basic Tone, Presence, Tone Curves, 8-Band HSL, 4-Way Color Grading, Local Semantic Masks, Detail, Vignette, and First-Class Organic Film Grain with 4 presets.
  - 7 On-Device AI workflows: Smart AI Culling, AI Auto-Develop ("De-Smartphone"), Semantic Batch Tone Matching, Cohesive Batch Style Matching (7 curated looks + Reference Match), Uniform Aspect-Ratio Smart AI Batch Crop, Organic Film Grain, and Tiled AI Super Resolution (2x/4x) with A4/A3 300 DPI Print Readiness.
  - Native GitHub Releases Auto-Updater (`DarkLabRelease`) and signed macOS 15+ `DarkLab.dmg` installer.

## Unreleased

- Navigator previews in Develop and Library now scale strictly inside `contentsRect()` with fixed Navigator height and `Ignored` horizontal size policy, preventing the Navigator image and left panel column from growing on repeated History clicks or preview repaints (FR-120).
- Classic darkroom panel design across Develop and Library: flat matte charcoal headers (`rgb(50, 50, 50)`) with left-column / right-column disclosure alignment, neutral gray panel bodies (`rgb(80, 80, 80)`), sharp edges, full-width etched bevel dividers plus subtle intra-group hairlines in Tone and Presence, custom upward-pointing pentagon slider pointers with upper tick marks, right-aligned slider labels and signed numeric readouts, slim dark-track scrollbars, matte tool strip and Previous/Reset bar, near-black module bar with separators, and neutral filmstrip active frames (FR-116..FR-119).
- Develop Basic tone is live end-to-end: Highlights, Shadows, Whites, and Blacks change the Preview and Export; Texture / Clarity / Dehaze refresh the Preview as you drag. Double-click a slider to reset it; arrow keys nudge by 1, Shift+arrows by 10.
- Side panels share one chrome: collapsible, rounded corners, and a small gap between sections. Crop no longer nests a second Crop group inside itself.
- Develop and Library filmstrip thumbnails paint at a fixed cell size again (no ant-wide slivers). A dedicated delegate draws each preview; the file name stays on hover.
- The macOS DMG now opens a TenPrint-branded drop window: drag `DarkLab.app` onto Applications on the dark maze background (same layout as the other studio installers).
- Classic density pass: compact 11px chrome, tighter module bar and panel headers, single-line Develop sliders, elided Library metadata, smaller color-grading wheels, quieter placeholder modules, and near-square 2px controls so the shell reads closer to Lightroom Classic without claiming Adobe pixel chrome.
- Develop sub-panels (Treatment, WB, Tone, Presence, and the other group blocks) collapse like Lightroom Classic, and panel chrome uses a 10px corner radius.
- Develop slider rows stay fixed-height and groups pack tightly when collapsed, so rounded shells no longer open airy gaps between controls.
- DarkLab checks GitHub Releases for a newer Community build on startup and from Help → Check for Updates. The photographer can update, dismiss, or skip a version; the matching installer downloads and installs (macOS copies into `/Applications/DarkLab.app`; Windows/Linux replace the packaged folder). HTTPS uses the bundled `certifi` CA store so packaged macOS builds verify GitHub. Catalog work still runs offline when the check fails (story 18.3).
- `scripts/sm1_fixture_shoot.py` and `src/smoke/sm1_fixture_shoot.py` prove the PRD SM-1 path at 200 synthetic JPEG originals (Import → cull → basic Develop → Export) with unchanged original hashes; unit tests use a smaller count for CI speed.
- GitHub Releases and the product gateway list macOS, Linux, and Windows installers when CI publishes a build (story 18.5).
- CI runs the milestone one-shoot smoke script on macOS, Linux, and Windows before the unit suite, proving Import → Flag → basic tone → Export and ADR-2 catalog layout on each OS (story 18.2).
- Develop and Export apply Texture, Clarity, and Dehaze to the Preview, histogram, and rendered JPEG/TIFF, not only store them in the catalog.
- GitHub Actions on `main` now builds frozen Linux (`DarkLab-linux-x86_64.tar.gz`) and Windows (`DarkLab-windows-x64.zip`) bundles alongside the signed macOS DMG, using the same PyInstaller flags and `pyexiv2` binary collection as `build_dmg.sh` (story 18.1).
- File and panel logs on Linux and Windows go to a user-writable folder (`~/.local/state/DarkLab/logs` or `%LOCALAPPDATA%/DarkLab/logs`) instead of the macOS-only `~/Library/Logs/DarkLab` path.
- The macOS `DarkLab.app` installer bundle now includes `pyexiv2`'s native libraries (`libexiv2.dylib` and its dependencies) and writes startup and panel logs to `~/Library/Logs/DarkLab/`, so the installed app launches cleanly from `/Applications` (story 18.4).
- Optimize Automation on the open catalog can run Optimize after idle time or on quit, with cancel and progress, and skips while an Import copy is in flight (story 22.8).
- Preview Cache Settings on the open catalog cap grid index JPEG size and quality and set optional 1:1 cache limits. Import and Rebuild Previews follow the grid caps. When discard is enabled, stale files under `previews/full/` are removed on open after the chosen number of days; grid index images in `previews/` are kept.
- Develop's filmstrip uses the same windowed loading as Library. Opening Develop on a large catalog decodes only the cells in view plus a few either side, then more as you scroll; decoded strip images are kept in a bounded cache of 400. Develop lists the photographs recorded in the catalog (like Library), so stray files in `previews/` no longer appear. Nothing in the catalog or the originals changes.
- Library opens and filters a 100 000-photograph catalog quickly. On the development reference machine `python scripts/bench_large_catalog.py` opens the Library in about 1 s (limit 2 s) and applies a Flag or Rating filter in well under 0.2 s. Filters and sorts now run in the catalog database, so the capture date of each photograph is stored in the catalog when it is imported instead of being read from every original at each open; File → Optimize Catalog stores it for photographs imported by an older DarkLab (until then they sort after dated photographs, in import order). The MISSING check covers only the rows in view, folder grouping no longer builds a path per photograph, only photographs that carry a mark are loaded for the grid, and the filmstrip draws only the cells in view. File → Check Catalog Integrity now shows a progress dialog. Originals are never touched.
- File → Optimize Catalog keeps a large archive responsive. It adds the lookups that make finding a photograph by its contents, its folder, or its pick and rating fast, refreshes the catalog's statistics, and compacts space left behind by removed photographs, with a progress dialog that names each step. The catalog is checked before and after, a damaged catalog is refused and left alone, and no photograph, mark, setting, or original is changed.
- Library opens a large catalog without decoding it. The list of photographs is read from the catalog database in pages instead of listing the `previews/` folder, so stray files in that folder are no longer shown as photographs. Grid images are decoded only for the rows in view (plus one row either side) as you scroll, and decoded images are kept in a bounded cache of 400, so scrolling through thousands of photographs stays flat in memory. Nothing in the catalog or the originals changes.
- Previews are disposable. If you delete a catalog's `previews/` folder to reclaim space, Library and Develop still list every photograph, and File → Rebuild Previews restores the grid images from the originals and reports any photograph whose original is missing. Original files and their stored hashes are never touched.
- A crash or power cut during a write no longer damages the catalog. Catalog writes commit whole, so the next open shows the last good state, and the integrity check rolls back an interrupted write instead of calling the catalog damaged. Catalog settings and index images are replaced as whole files. Opening a catalog saved by an older DarkLab now backs it up first (into the folder beside the catalog), then upgrades it in one step; if the backup or the upgrade fails, the catalog is left as it was. A catalog saved by a newer DarkLab is refused with a message to update. Originals are never touched.
- DarkLab checks the catalog's integrity before trusting it. Opening a catalog, and launching with a remembered one, runs a quick check; a torn or damaged catalog is refused with a plain message instead of being shown as healthy, and the launch window offers the catalog chooser again. File → Back Up Catalog now refuses to write a backup when the check fails, so a bad copy never looks like a good one. File → Check Catalog Integrity runs the full check on the open catalog and shows the result. Checks only read the catalog and never touch the originals.
- Develop's Basic section now has working White Balance and Presence. Temp (neutral 5500) and Tint, plus Texture, Clarity, Dehaze, Vibrance, and Saturation, are stored per photograph and come back when the catalog is reopened, and History and Reset treat them like the other tone sliders. The WB menu fills Temp and Tint from As Shot (neutral), a light preset, or Auto, which reads them from the photograph's own colors; either value stays editable and the menu then reads Custom. Temp, Tint, Vibrance, and Saturation change the Preview, the histogram, and Export; Texture, Clarity, and Dehaze are stored but do not change the picture yet. The original file is never touched.
- Library's Sort control now offers Capture Time, File Name, Import Time, and Rating, and the grid and filmstrip follow it. Capture Time uses the date stored in the original (oldest first) and falls back to the file date; File Name uses the original's name instead of the index image's number; Import Time keeps the order of import; Rating goes from five stars down. Ties keep import order, and sorting never changes a mark, a setting, or a file.
- Library's Folders section lists each directory that holds originals from the catalog, with its photo count, and selecting one shows only those photographs. A folder is a view of where the originals are; nothing is copied. A directory renamed or removed outside DarkLab shows as MISSING after the next refresh, and Relink Folder points it at the new directory once every file is there with the same contents, keeping Develop Settings and marks. The old disk browser tree is gone.
- Develop has a Clipping button next to Before/After. While it is on, the Preview paints pixels with a channel at the top of the range red and at the bottom blue, following exposure and contrast changes. The histogram is unchanged by it, turning it off restores the plain Preview, and it adds no History Step, changes no setting, and never touches the original.
- Develop lists History Steps for the photograph on screen. Each settled tone or crop change is a Step, picking an older Step puts those settings back and stores them, and a change made after that replaces the later Steps. Before/After shows the photograph with its import settings and switches back without adding a Step or changing a control. A fix ships with it: other sliders that share a name with a tone slider (for example Contrast or Highlights in Effects) no longer overwrite the stored tone.
- Library Export renders the selected photographs as JPEG or TIFF from their originals, with the saved crop and Exposure and Contrast, at the chosen long edge in sRGB. The built-in Preset is JPEG, sRGB, long edge 2048, no watermark; your own Presets keep format, size, color space, output sharpening, and watermark text. Photos whose original is missing are skipped and named, the dialog says in plain words why Export is unavailable, and Export never changes an original or adds files to the catalog. The old Export button that copied the small index images is gone.
- Develop has a Crop section: Left, Top, Right, Bottom, Angle (straighten), and a Lock aspect ratio switch. The Preview shows the cropped view, the values are stored per photograph in the catalog and come back when it is reopened, Reset returns the empty crop, and the original file is never touched.
- Library filters by Flag (Picked, Rejected, Unflagged) and Color Label as well as filename and Rating. The filters combine, the grid count matches what they select, and Clear brings back the whole catalog. Filtering never changes a mark or an original. Body label contrast on the dark theme is now checked against 4.5:1.
- Rating, Flag, and Color Label set in the Library are stored in the catalog and come back when it is reopened. Develop shows the same marks for the photograph it displays. Older catalogs gain the new columns when opened, and the original file is never touched.
- Develop remembers the six Tone sliders (Exposure, Contrast, Highlights, Shadows, Whites, Blacks) for each photograph in the catalog. Reopening the catalog shows the same values, other stored settings are kept, and the original file is never touched.
- File → Back Up Catalog writes a timestamped copy (database, previews, settings) beside the catalog. A backup is a catalog folder, so Open Catalog restores it, and restoring never touches the originals. If the destination cannot be written, the open catalog is left as it was and the error is shown.
- A photograph whose original was removed outside DarkLab stays in the Library and shows a MISSING badge. Relinking to a file with the same contents clears the badge and keeps the Develop Settings; a different file needs an explicit confirmation.
- Develop Settings can be written to an XMP sidecar next to the original under a DarkLab namespace. Writing leaves the original untouched and keeps tags from other applications. Importing the same original into a new catalog restores those settings.
- The Library Thumbnails slider and the index images match when the Library opens. Moving the slider changes that size.
- Removing an index image clears the Navigator. The deleted photograph no longer stays on that preview.
- Library can remove index images from the catalog. The choice is to delete only the index image, or to delete the original file from disk as well.
- The Import side panel stays within its width. Long names and the metadata note wrap instead of opening a horizontal scrollbar.
- Import separates File Renaming, Metadata, and Destination into shaded blocks. Destination keeps its folder presets. The top bar, the source, the grid, and the bottom bar are separate bands.
- Import keeps Copy, Move, and Add in one row. Assisted Culling sits apart from that choice. The Add caption appears only while Add is selected.
- Import skips a photograph whose contents are already in the catalog. The same file is never added twice. "Import duplicates as new photos" records a second copy at a different path. A skip does not change the existing photograph and does not copy or move the file.
- Import shows the selected count and size, and the commit button stays off until something is selected. Copy leaves the originals in place. Move removes an original only after the copy matches its size.
- Importing photographs writes an index image into the open catalog, and the Library grid shows those images when the import dialog closes.
- A new catalog opens with an empty Library. The grid lists that catalog's index images, and it stays empty until some exist.
- A catalog is a folder. It records imported folder paths, stores index images, and keeps that catalog's settings. Originals stay on disk. Which catalog opens at launch stays outside the folder.
- The workspace opens only after a catalog is current. Select Catalog offers Open and New; Quit exits.
- Catalog Settings chooses the catalog at launch: always ask, the most recent catalog, or one pinned catalog. Opening another catalog does not change the pin.
- File → New Catalog creates a catalog, and the next launch reopens the last one. A display below 1920×1080 no longer blocks startup.
- Added the module shell: Library browser, Develop panel, and empty Map, Book, Slideshow, Print, and Web modules. Import can summarize a selection before a catalog exists.
- Published the product baseline: Classic workflow parity, a PRD, architecture, and an epic breakdown. The first milestone is one shoot from import to JPEG export. Adobe catalog compatibility and pixel-identical rendering are explicitly out.
