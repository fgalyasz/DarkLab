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
