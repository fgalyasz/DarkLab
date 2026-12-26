# PRD — DarkLab v2.4: Sequential Phase-on-Phase Processing & Linear Per-Action Non-Destructive History

**Product:** DarkLab (macOS 15+ native Swift 6 / Metal / Core Image / PhotoKit)  
**Baseline:** `prd-DarkLab-persistent-edit-history` (`v2.3.0`)  
**Scope:** Ensure every AI, sampling, preset, and manual edit phase analyzes and builds incrementally on the rendered output of the preceding phase rather than resetting to `Original`, and persist every discrete edit action in execution order inside DarkLab for Lightroom-style linear undo/redo while keeping Apple Photos synced to the latest non-destructive state.

---

## Functional Requirements

- **FR-426 (Phase-on-Phase Rendered Input for All AI & Sampling Operations):**
  - Provide `StudioViewModel.loadCurrentRenderedCGImage(for:includeCrop:)` to render the active recipe (all preceding phases) via `RenderPipeline.render` before running AI Auto-Develop, AI White Balance, AI Basic Tone, Tone Match, Style Match (extract & normalize), or Smart Crop.
  - Sample `applyEyedropper` and live hover RGB preview from `renderedCI ?? activePreviewCI ?? activeOriginalCI` so WB sampling reflects prior crop, rotation, tone, and color phases.
  - Transform source imagery through `GeometryStage` before `SemanticMaskGenerator.generateMask` and invalidate/re-resolve cached semantic masks when `geometry` changes.
- **FR-427 (Incremental Phase-Preserving AI Auto-Develop & Scoped AI):**
  - Extend `AIAutoDevelopSolver.solve(stats:baseRecipe:naturalCamera:strength:)` to preserve `.identity` baseline calibration when `baseRecipe == .identity`, and apply incremental residual tone/color/de-smartphone adjustments onto `baseRecipe` when `baseRecipe != .identity` while preserving `geometry`, `portraitDepth`, `colorGrading`, `vignette`, existing `masks`, and existing `filmGrain`.
  - Add scoped `AIAutoDevelopSolver.solveWhiteBalance(stats:baseRecipe:)` and `AIAutoDevelopSolver.solveBasicTone(stats:baseRecipe:)`, wired to the White Balance and Basic Tone `"AI"` buttons.
- **FR-428 (Incremental Phase-Preserving Tone Match, Style Match, Smart Crop & Presets):**
  - Update `StyleApplier.applyStyleGrade` to compose contrast, curve lifts, vibrance/saturation, warmth, shadow/highlight color wheels (Cartesian vector addition), and grain incrementally onto `base` without wiping `geometry`, `portraitDepth`, `masks`, or `midtones`/`global` grading.
  - Update `SmartCropSolver.solve(..., preserving:)` to preserve prior `rotation90`, `flipHorizontal`, `flipVertical`, `verticalPerspective`, and `horizontalPerspective`.
  - Add `RecipeSync.applyPreset(_:onto:)` so presets preserve `geometry`, `portraitDepth`, `masks`, `printIntent`, and untouched groups while blending smoothly from `base`.
- **FR-429 (Structured Linear Per-Action History):**
  - Add `EditActionKind` and extend `HistoryEntry` with `detail: String?` and `actionKind: EditActionKind` (backward-compatible `Codable` decoding for v2.3 payloads).
- **FR-430 (Exact Gesture-Boundary Action Recording):**
  - Add `StudioViewModel.previewRecipe(_:)` for continuous 60 fps dragging without history spam and `StudioViewModel.commitRecipeAction(label:detail:actionKind:)` on gesture release, recording distinct per-control labels and formatted value details without dropping consecutive distinct actions.
- **FR-431 (Unbounded DarkLab Local Persistence & Apple Photos Latest-State Sync):**
  - Persist the complete untrimmed linear action sequence in DarkLab (`EditHistoryStore` SQLite WAL + `.darklab-edit.json`), prefer the richer local DarkLab history during `reconcileDocument` when recipes match, refresh `activeSession` after Apple Photos `commitDocument`, avoid attaching edit history to baked `Save as New Copy` assets, and preserve `AssetEditDocument` in `PhotosExtensionProcessor`.
- **FR-432 (Lightroom-Style Action History Panel):**
  - Display step count badge, auto-saved indicator, formatted `detail` value readouts, active/future styling, Undo/Redo buttons, and a quick `"Original"` jump button in `ActionHistoryPanelView`.

---

## Non-Functional Requirements
- **NFR-423:** Zero generation loss — all phases evaluate in a single 16-bit `RGBAh` `RenderPipeline` pass from the immutable original.
- **NFR-424:** Per-step SQLite upsert completes in `< 5 ms` off the critical render path.
- **NFR-425:** `>= 95%` deterministic unit test coverage across `DarkLabCoreTests` and `DarkLabMacTests`.
