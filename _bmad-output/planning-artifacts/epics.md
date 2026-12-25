---
project_name: DarkLab v2
prd: _bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/prd.md
architecture: _bmad-output/planning-artifacts/architecture.md
status: final
updated: 2026-12-25
---

# DarkLab v2 — Epics & Implementation-Ready Stories

This document defines **9 Epics (`V2-1`..`V2-9`)** and **32 Stories (`V2-1.1`..`V2-9.4`)** for DarkLab v2. Every story includes a **Cost-Effective Implementation Blueprint** with exact target files, function signatures (≤10 lines per function), schema keys, and deterministic unit test targets (`>= 95%` line coverage).

---

## Epic V2-1 (`P0`): Foundation, Legacy v1 Archival & Shared Swift Package Workspace

### Story V2-1.1: Archive Legacy Python v1 & Scaffold Swift 6 Multi-Package Workspace
- **Business Goal:** Establish the Swift 6 multi-package workspace for macOS 15+ and archive v1 Python code cleanly without losing git history.
- **Out of Scope:** App UI views, PhotoKit queries, or Metal shaders.
- **FR Links:** `FR-201`, `FR-230`, `NFR-207`, `NFR-208`
- **Acceptance Criteria:**
  - **Given** the DarkLab repository at `main`, **When** `legacy-v1/` archival and Swift Package scaffolding complete, **Then** `swift test` passes across `DarkLabCore`, `DarkLabRender`, `DarkLabAI`, and `DarkLabPhotos`, and `.github/workflows/tests.yml` runs `swift test` on `macos-15`.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Package.swift`, `Packages/DarkLabCore/Package.swift`, `Packages/DarkLabRender/Package.swift`, `Packages/DarkLabAI/Package.swift`, `Packages/DarkLabPhotos/Package.swift`, `Apps/DarkLabMac/Package.swift`, `.github/workflows/tests.yml`, `legacy-v1/` (moved `src/`, `tests/`, `main.py`, `requirements.txt`).
  - **Contracts:** `public enum DarkLabBuildInfo { public static let recipeVersion = "2.0" }`
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/BuildInfoTests.swift` (verifies package links and version constant).

### Story V2-1.2: Canonical `EditRecipe` v2.0, JSON Codec, History & Snapshots
- **Business Goal:** Provide a single `Sendable`, `Codable` `EditRecipe` model with forward-compatible JSON round-trip and unlimited Undo/Redo history.
- **Out of Scope:** Metal rendering or UI sliders.
- **FR Links:** `FR-207`, `FR-209`, `NFR-206`
- **Acceptance Criteria:**
  - **Given** an `EditRecipe` with tone, HSL, color grading, film grain, crop, and masks, **When** encoded to JSON and decoded (including with unknown future keys), **Then** all known values round-trip identically and missing keys default to identity.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Recipe/EditRecipe.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Recipe/RecipeCodec.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/History/EditHistoryStack.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/History/EditSnapshot.swift`.
  - **Contracts:** `public struct EditRecipe: Codable, Equatable, Sendable`, `RecipeCodec.encode(_ recipe: EditRecipe) throws -> Data`, `RecipeCodec.decode(_ data: Data) throws -> EditRecipe`, `EditHistoryStack.push(_ recipe: EditRecipe, label: String)`, `undo() -> EditRecipe?`, `redo() -> EditRecipe?`.
  - **Schema Keys:** `formatIdentifier = "com.tenprintsoftware.darklab.recipe"`, `formatVersion = "2.0"`, `wb`, `tone`, `presence`, `toneCurve`, `hsl`, `colorGrading`, `detail`, `geometry`, `masks`, `vignette`, `filmGrain`, `printIntent`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/EditRecipeTests.swift`, `EditHistoryStackTests.swift` (round-trip, unknown keys, corrupt JSON error, undo/redo branching).

### Story V2-1.3: Optional Local Folder Source & Immutable Sidecar Store
- **Business Goal:** Allow editing photos in local disk folders with `.darklab-edit.json` sidecars while keeping original files untouched.
- **Out of Scope:** Apple Photos `PhotoKit` integration.
- **FR Links:** `FR-205`, `NFR-205`
- **Acceptance Criteria:**
  - **Given** a local folder with JPEG/HEIC/DNG files, **When** edits are saved, **Then** `.darklab-edit.json` is written atomically beside the file and the original file's SHA-256 hash is unchanged.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/Local/LocalFolderSource.swift`, `Packages/DarkLabPhotos/Sources/DarkLabPhotos/Local/SidecarRecipeStore.swift`, `Packages/DarkLabPhotos/Sources/DarkLabPhotos/Local/BookmarkStore.swift`.
  - **Contracts:** `LocalFolderSource.scan(folderURL: URL) async throws -> [LocalPhotoAsset]`, `SidecarRecipeStore.load(for imageURL: URL) throws -> EditRecipe?`, `SidecarRecipeStore.save(_ recipe: EditRecipe, for imageURL: URL) throws`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/LocalFolderSourceTests.swift` (temp dir scan, sidecar write/read, SHA-256 original immutability, permission/corrupt sidecar negative tests).

### Story V2-1.4: Disposable SQLite Analysis & Thumbnail Cache
- **Business Goal:** Persist Vision culling metrics, feature prints, and scene classifications locally for `< 50 ms` re-ranking across 500+ photos.
- **Out of Scope:** Vision feature extraction itself.
- **FR Links:** `FR-214`, `NFR-202`
- **Acceptance Criteria:**
  - **Given** 500 cached `CachedPhotoAnalysis` records, **When** queried by `assetId` and `modificationDate`, **Then** stale dates miss and valid records load in `< 50 ms`.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/Cache/AnalysisCacheStore.swift`, `Packages/DarkLabPhotos/Sources/DarkLabPhotos/Cache/CachedPhotoAnalysis.swift`.
  - **Contracts:** `AnalysisCacheStore.upsert(_ record: CachedPhotoAnalysis) throws`, `fetch(assetId: String, modificationDate: Date) throws -> CachedPhotoAnalysis?`, `purgeAll() throws`.
  - **SQLite Keys:** Table `photo_analysis(asset_id TEXT PRIMARY KEY, mod_timestamp REAL NOT NULL, metrics_json BLOB NOT NULL, feature_print BLOB)`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/AnalysisCacheStoreTests.swift` (CRUD, stale modDate invalidation, 500-row batch read).

---

## Epic V2-2 (`P0`): Native Apple Photos Round-Trip (`PhotoKit`) & Studio App Shell

### Story V2-2.1: `PhotoLibraryRepository` & TCC Permission State Machine
- **Business Goal:** Browse Apple Photos collections and asset metadata natively with graceful macOS TCC permission handling.
- **Out of Scope:** Saving edited renders back to Photos.
- **FR Links:** `FR-202`
- **Acceptance Criteria:**
  - **Given** TCC states `notDetermined`, `authorized`, `limited`, or `denied`, **When** `PhotoLibraryRepository` initializes, **Then** it maps each state cleanly and enumerates collections (`Recents`, `Favorites`, User Albums, Smart Albums, Bursts) when authorized.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/PhotoLibraryRepository.swift`, `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/PhotoLibraryModels.swift`.
  - **Contracts:** `public protocol PhotoLibraryProviding: Sendable`, `authorizationState() -> PhotoPermissionState`, `fetchCollections() async throws -> [PhotoCollectionItem]`, `fetchAssets(in collectionId: String) async throws -> [PhotoAssetItem]`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/PhotoLibraryRepositoryTests.swift` (mocked `PhotoLibraryProviding` covering all permission states and ProRAW/HEIC/LivePhoto badges).

### Story V2-2.2: On-Demand iCloud Original Loader & `PHAdjustmentData` Decoder
- **Business Goal:** Download iCloud Originals on demand with progress/cancellation and restore any existing DarkLab `EditRecipe` from `PHAdjustmentData`.
- **Out of Scope:** Writing `PHContentEditingOutput`.
- **FR Links:** `FR-202`, `FR-203`
- **Acceptance Criteria:**
  - **Given** an asset with `PHAdjustmentData` (`com.tenprintsoftware.darklab.recipe` v2.0) or external editor data, **When** loaded, **Then** DarkLab recipes restore the `EditRecipe` and external data flags `hasExternalEdits = true`.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/AssetEditingLoader.swift`, `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/AdjustmentDataCodec.swift`.
  - **Contracts:** `AdjustmentDataCodec.canHandle(_ data: PHAdjustmentData?) -> Bool`, `AdjustmentDataCodec.decode(_ data: PHAdjustmentData) throws -> EditRecipe`, `AssetEditingLoader.loadEditingSession(for assetId: String, progress: @Sendable (Double) -> Void) async throws -> LoadedEditingSession`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/AdjustmentDataCodecTests.swift` (v2.0 decode, foreign formatId rejected, corrupt payload error).

### Story V2-2.3: Non-Destructive Save Back to Apple Photos (`PHContentEditingOutput`)
- **Business Goal:** Save rendered JPEG/HEIF edits and `EditRecipe` `PHAdjustmentData` back to Apple Photos so iCloud syncs and "Revert to Original" always works.
- **Out of Scope:** Multi-photo batch queue.
- **FR Links:** `FR-203`, `NFR-205`
- **Acceptance Criteria:**
  - **Given** a `LoadedEditingSession` and rendered `Data`, **When** `AssetEditingSaver.commit` runs, **Then** `PHContentEditingOutput` carries `renderedContentURL` and `com.tenprintsoftware.darklab.recipe` v2.0 `adjustmentData` without altering the underlying original.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/AssetEditingSaver.swift`.
  - **Contracts:** `public protocol PhotoAssetCommitting: Sendable`, `AssetEditingSaver.commit(session: LoadedEditingSession, renderedData: Data, recipe: EditRecipe) async throws`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/AssetEditingSaverTests.swift` (mocked commit verifier checking `formatIdentifier`, `formatVersion`, and error propagation).

### Story V2-2.4: Batch Save Back Queue with Progress & Atomic Commits
- **Business Goal:** Save N edited photos back to Apple Photos reliably with bounded concurrency, cancellation, and per-asset error reporting.
- **Out of Scope:** Render pipeline implementation.
- **FR Links:** `FR-204`
- **Acceptance Criteria:**
  - **Given** 10 selected assets where 1 fails, **When** `BatchSaveCoordinator.run` executes, **Then** 9 commit atomically, progress updates `0..1`, and the summary reports the exact failed asset ID.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/BatchSaveCoordinator.swift`.
  - **Contracts:** `BatchSaveCoordinator.run(items: [BatchSaveItem], maxConcurrency: Int, onProgress: @Sendable (BatchSaveProgress) -> Void) async -> BatchSaveSummary`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/BatchSaveCoordinatorTests.swift` (success, partial failure, cancellation).

### Story V2-2.5: Photomator-Class macOS SwiftUI Studio Shell
- **Business Goal:** Deliver the 3-surface macOS 15+ studio shell (Albums/Folders Sidebar, Library Grid + Filmstrip, Develop Canvas + Inspector) with Before/After and shortcuts.
- **Out of Scope:** Individual AI tool panels (added in Epics V2-4..V2-9).
- **FR Links:** `FR-206`, `FR-209`
- **Acceptance Criteria:**
  - **Given** `Apps/DarkLabMac`, **When** opened, **Then** users switch between Apple Photos Albums and Local Folders, open a photo in Develop, toggle Before/After (`\`), and trigger Undo/Redo (`Cmd+Z`).
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabMac/DarkLabMacApp.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/StudioRootView.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/SidebarView.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/LibraryGridView.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/DevelopWorkspaceView.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/State/StudioViewModel.swift`.
  - **Contracts:** `@MainActor @Observable public final class StudioViewModel` with `selectSource(_ source: LibrarySource)`, `openInDevelop(_ asset: PhotoAssetItem)`, `toggleBeforeAfter()`, `undo()`, `redo()`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/StudioViewModelTests.swift` (state transitions, source switching, undo/redo wiring).

---

## Epic V2-3 (`P0`): 16-bit Linear Metal / Core Image Develop Engine & Organic Film Grain

### Story V2-3.1: 16-bit `RGBAh` Render Graph — Stages 1–5 (Decode, Geometry, WB, Basic Tone, Presence)
- **Business Goal:** Implement the linear 16-bit `RGBAh` Core Image pipeline for decode, ProRAW/Gain Map handling, geometry, WB, basic tone, and presence.
- **Out of Scope:** Curves, HSL, Color Grading, Masks, Film Grain.
- **FR Links:** `FR-207`, `FR-208`
- **Acceptance Criteria:**
  - **Given** an `EditRecipe` with `exposure = +1.0` and `temp = 6500`, **When** rendered in `DarkLabRender`, **Then** output pixels are linear `RGBAh` with higher mean luminance and warmer channel balance than identity.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabRender/Sources/DarkLabRender/Pipeline/RenderPipeline.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/DecodeStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/GeometryStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/WhiteBalanceStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/BasicToneStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/PresenceStage.swift`.
  - **Contracts:** `RenderPipeline.render(_ input: CIImage, recipe: EditRecipe) -> CIImage`.
  - **Unit Tests:** `Packages/DarkLabRender/Tests/DarkLabRenderTests/BasicStagesTests.swift` (identity passthrough, exposure EV delta, WB shift, crop dimensions).

### Story V2-3.2: Advanced Color Pipeline — Stages 6–8 (Curves, 8-Band HSL, 4-Way Color Grading)
- **Business Goal:** Implement Lightroom Classic-caliber Parametric/Point Tone Curves, 8-Band HSL Mixer, and 4-Way Color Grading Wheels in linear space.
- **Out of Scope:** Local masks and film grain.
- **FR Links:** `FR-207`, `FR-208`
- **Acceptance Criteria:**
  - **Given** a non-linear point curve, HSL orange hue shift, and warm shadow grading wheel, **When** rendered, **Then** tones and targeted hue bands shift deterministically without NaN/clipped values.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabRender/Sources/DarkLabRender/Stages/ToneCurveStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/HSLMixerStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/ColorGradingStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Shaders/ColorGrading.metal`.
  - **Contracts:** `ToneCurveStage.apply(_ image: CIImage, curve: ToneCurveSettings) -> CIImage`, `HSLMixerStage.apply(_ image: CIImage, hsl: HSLSettings) -> CIImage`, `ColorGradingStage.apply(_ image: CIImage, grading: ColorGradingSettings) -> CIImage`.
  - **Unit Tests:** `Packages/DarkLabRender/Tests/DarkLabRenderTests/ColorPipelineTests.swift` (curve monotonicity, orange HSL isolation, color wheel tinting).

### Story V2-3.3: Local Masks Compositor, Detail & Vignette — Stages 9, 11, 12
- **Business Goal:** Composite semantic and geometric local masks with per-mask adjustments, natural sharpening, noise reduction, and post-crop vignette.
- **Out of Scope:** AI mask generation (Epic V2-5).
- **FR Links:** `FR-207`, `FR-208`
- **Acceptance Criteria:**
  - **Given** a radial or semantic `CIImage` mask with `+0.7 EV` local exposure, **When** composited, **Then** masked pixels brighten while unmasked background pixels remain unchanged.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabRender/Sources/DarkLabRender/Stages/MaskCompositeStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/DetailStage.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/VignetteStage.swift`.
  - **Contracts:** `MaskCompositeStage.apply(_ image: CIImage, masks: [LocalMask], resolvedMasks: [UUID: CIImage]) -> CIImage`, `DetailStage.apply(_ image: CIImage, detail: DetailSettings) -> CIImage`.
  - **Unit Tests:** `Packages/DarkLabRender/Tests/DarkLabRenderTests/MaskAndDetailTests.swift`.

### Story V2-3.4: First-Class Organic Film Grain Metal Shader (Feature #6) — Stage 13
- **Business Goal:** Add physically-inspired, luminance-weighted multi-octave Metal film grain to eliminate clinical smartphone sharpness.
- **Out of Scope:** Print output sharpening (Epic V2-9).
- **FR Links:** `FR-210`, `NFR-201`
- **Acceptance Criteria:**
  - **Given** `FilmGrainSettings(amount: 0.4, size: 0.5, roughness: 0.3, seed: 42)`, **When** rendered twice with the same seed, **Then** output is bit-identical and midtones receive stronger grain modulation than pure clipped highlights.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabRender/Sources/DarkLabRender/Shaders/FilmGrain.metal`, `Packages/DarkLabRender/Sources/DarkLabRender/Stages/FilmGrainStage.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Presets/FilmGrainPreset.swift`.
  - **Contracts:** `FilmGrainStage.apply(_ image: CIImage, settings: FilmGrainSettings) -> CIImage`, `FilmGrainPreset.builtIn` (`portra400Fine`, `trix400`, `cinestill800T`, `naturalSensor`).
  - **Unit Tests:** `Packages/DarkLabRender/Tests/DarkLabRenderTests/FilmGrainStageTests.swift` (determinism by seed, zero amount = identity, luminance weighting check).

### Story V2-3.5: 60fps Metal Canvas, Live Histogram, Clipping Overlay & Copy/Paste/Auto-Sync
- **Business Goal:** Wire the 14-stage pipeline to a 60fps `MTKView`, live 256-bin RGB histogram, clipping overlay, and selective Copy/Paste + Auto-Sync.
- **Out of Scope:** AI tools.
- **FR Links:** `FR-206`, `FR-208`, `FR-209`, `FR-211`, `NFR-201`
- **Acceptance Criteria:**
  - **Given** a selected hero and 3 target photos, **When** copying only `FilmGrain` + `ColorGrading` and pasting, **Then** targets keep their own `WhiteBalance` and `Crop`.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabRender/Sources/DarkLabRender/Analysis/HistogramCalculator.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Presets/RecipeSync.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/MetalCanvasView.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/InspectorView.swift`.
  - **Contracts:** `HistogramCalculator.compute(_ image: CIImage) -> RGBHistogram`, `RecipeSync.apply(groups: Set<RecipeGroup>, from source: EditRecipe, to target: EditRecipe) -> EditRecipe`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/RecipeSyncTests.swift`, `Packages/DarkLabRender/Tests/DarkLabRenderTests/HistogramCalculatorTests.swift`.

---

## Epic V2-4 (`P0`): AI Feature #1 — Smart AI Culling ("Select Best Shots")

### Story V2-4.1: On-Device Vision Quality Metric Extractor
- **Business Goal:** Extract eye openness, smile, subject sharpness, exposure health, framing, and `VNFeaturePrintObservation` embeddings on-device.
- **Out of Scope:** UI sliders or Apple Photos album writes.
- **FR Links:** `FR-212`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a sharp portrait vs. a blurred image, **When** `CullMetricExtractor.analyze` runs, **Then** the sharp portrait scores measurably higher `sharpnessScore` with zero network calls.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Culling/CullMetricExtractor.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Culling/PhotoQualityMetrics.swift`.
  - **Contracts:** `CullMetricExtractor.analyze(cgImage: CGImage) async throws -> PhotoQualityMetrics`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/CullMetricExtractorTests.swift` (synthetic sharp checkerboard vs. Gaussian-blurred image).

### Story V2-4.2: Deterministic Burst Grouping & Weighted `CullScorer`
- **Business Goal:** Group near-duplicate bursts and re-rank 500+ cached photos in `< 50 ms` using configurable weights and hard-defect rules.
- **Out of Scope:** Apple Photos writes.
- **FR Links:** `FR-212`, `FR-213`, `FR-214`, `NFR-202`
- **Acceptance Criteria:**
  - **Given** 500 `PhotoQualityMetrics` items and `CullWeights`, **When** `CullScorer.rank` runs, **Then** it finishes in `< 50 ms`, marks closed-eye frames as `reject`, and picks 1 winner per burst.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Culling/CullScorer.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Culling/BurstGrouper.swift`.
  - **Contracts:** `CullScorer.rank(_ items: [CullInput], weights: CullWeights) -> [CullResult]`, `BurstGrouper.group(_ items: [BurstInput], threshold: Float) -> [[String]]`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/CullScorerTests.swift` (500-item latency & determinism, blink penalty, burst winner).

### Story V2-4.3: Smart Cull UI & Apple Photos Favorites / Album Sync
- **Business Goal:** Provide weight sliders, Keep/Maybe/Reject filters, and 1-click sync of Picks to Apple Photos Favorites or `"DarkLab Selects"` album.
- **Out of Scope:** Batch Tone/Style/Crop tools.
- **FR Links:** `FR-213`
- **Acceptance Criteria:**
  - **Given** 5 `keep` and 3 `reject` photos, **When** clicking "Sync Picks to Favorites", **Then** only the 5 `keep` assets are favorited in Apple Photos and rejects require explicit confirmation before trashing.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabPhotos/Sources/DarkLabPhotos/PhotoKit/PhotoLibraryActions.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/SmartCullView.swift`.
  - **Contracts:** `PhotoLibraryActions.setFavorites(assetIds: [String], isFavorite: Bool) async throws`, `PhotoLibraryActions.createAlbum(named title: String, assetIds: [String]) async throws`.
  - **Unit Tests:** `Packages/DarkLabPhotos/Tests/DarkLabPhotosTests/PhotoLibraryActionsTests.swift`.

---

## Epic V2-5 (`P0`): AI Feature #2 — On-Device AI Auto-Develop ("De-Smartphone" Camera Look)

### Story V2-5.1: On-Device Scene Classifier & Semantic Mask Generator
- **Business Goal:** Classify photo scenes and generate Subject, Sky, Background, and Skin semantic masks locally via Apple Vision.
- **Out of Scope:** Tone-matching solver.
- **FR Links:** `FR-215`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a portrait or landscape `CGImage`, **When** `SemanticMaskGenerator.generate` runs, **Then** normalized grayscale mask buffers are returned for requested semantic targets.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Segmentation/SemanticMaskGenerator.swift`, `Packages/DarkLabAI/Sources/DarkLabAI/Scene/SceneClassifier.swift`.
  - **Contracts:** `SceneClassifier.classify(_ cgImage: CGImage) async throws -> SceneProfile`, `SemanticMaskGenerator.generateMask(for kind: SemanticMaskKind, in cgImage: CGImage) async throws -> CIImage?`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/SceneAndMaskTests.swift`.

### Story V2-5.2: Editable `AIAutoDevelopSolver` & "De-Smartphone" Natural Camera Calibration
- **Business Goal:** Translate scene analysis into editable `EditRecipe` sliders and Subject Relight masks that remove harsh smartphone HDR/oversharpening.
- **Out of Scope:** Batch UI.
- **FR Links:** `FR-215`, `FR-216`
- **Acceptance Criteria:**
  - **Given** an underexposed backlit portrait profile, **When** `AIAutoDevelopSolver.solve` runs with `naturalCameraMode = true`, **Then** it outputs bounded `exposure`, `highlights`, `shadows`, negative `texture`/halo softening, and a Subject Relight mask.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/AI/AIAutoDevelopSolver.swift`, `Packages/DarkLabAI/Sources/DarkLabAI/Scene/SceneStatsExtractor.swift`.
  - **Contracts:** `AIAutoDevelopSolver.solve(stats: SceneStats, naturalCamera: Bool, strength: Float) -> EditRecipe`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/AIAutoDevelopSolverTests.swift` (backlit portrait, overexposed landscape, zero strength = identity).

### Story V2-5.3: 1-Click Single & Batch AI Auto-Develop UI
- **Business Goal:** Expose 1-click AI Auto-Develop and Batch AI Auto-Develop with Strength slider, Natural Camera toggle, and per-photo Undo.
- **Out of Scope:** Tone/Style/Crop batch tools.
- **FR Links:** `FR-215`, `FR-216`, `FR-209`
- **Acceptance Criteria:**
  - **Given** 10 selected photos, **When** running Batch AI Auto-Develop, **Then** each photo is analyzed on its own pixels and pushes one atomic history step.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabMac/Views/AIAutoDevelopBar.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/State/BatchAIController.swift`.
  - **Contracts:** `BatchAIController.runAutoDevelop(assetIds: [String], naturalCamera: Bool, strength: Float) async`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/BatchAIControllerTests.swift`.

---

## Epic V2-6 (`P1`): AI Feature #3 — Semantic Target-Aware Batch Tone Matching

### Story V2-6.1: Semantic Target Sampler (`Skin Tones`, `Global`, `Sky & Foliage`, `Custom`)
- **Business Goal:** Sample OKLab/CIELAB luminance and chromaticity statistics inside the user's chosen semantic target mask.
- **Out of Scope:** Solving `EditRecipe` deltas.
- **FR Links:** `FR-217`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a Reference and Target image with `anchor = .skinTones`, **When** `SemanticTargetSampler.sample` runs, **Then** it isolates face/skin pixels and returns trimmed `OKLabStats` unaffected by background color.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Matching/SemanticTargetSampler.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Matching/OKLabStats.swift`.
  - **Contracts:** `SemanticTargetSampler.sample(cgImage: CGImage, anchor: ToneMatchAnchor) async throws -> OKLabStats`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/SemanticTargetSamplerTests.swift`.

### Story V2-6.2: Pure `ToneMatchSolver` with Natural-Bounds Guardrails
- **Business Goal:** Solve per-photo editable `Temp`, `Tint`, `Exposure`, `Highlights`, `Shadows`, and Orange/Red HSL deltas from Reference vs. Target `OKLabStats`.
- **Out of Scope:** UI strip.
- **FR Links:** `FR-217`, `FR-219`
- **Acceptance Criteria:**
  - **Given** warm vs. cool skin `OKLabStats` and an extreme neon night outlier, **When** `ToneMatchSolver.solve` runs, **Then** normal targets align smoothly and the extreme outlier clamps safely with `warning = .mixedLighting`.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Matching/ToneMatchSolver.swift`.
  - **Contracts:** `ToneMatchSolver.solve(reference: OKLabStats, target: OKLabStats, baseRecipe: EditRecipe, strength: Float) -> ToneMatchOutcome`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/ToneMatchSolverTests.swift` (identity, warm/cool shift, clamping & outlier warning).

### Story V2-6.3: Multi-Photo Tone Match Studio UI
- **Business Goal:** Let users pick a Hero photo, choose Match Anchor (`Skin Tones`, `Global`, `Sky & Foliage`, `Custom`), scrub `Match Strength`, and commit.
- **Out of Scope:** Style matching.
- **FR Links:** `FR-217`, `FR-218`
- **Acceptance Criteria:**
  - **Given** 4 selected photos, **When** adjusting `Match Strength` from `0%` to `100%`, **Then** the Series Comparison Strip updates live and committing saves editable sliders per photo.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabMac/Views/ToneMatchSheet.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/State/ToneMatchViewModel.swift`.
  - **Contracts:** `ToneMatchViewModel.recompute(strength: Float)` and `commit() async`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/ToneMatchViewModelTests.swift`.

---

## Epic V2-7 (`P1`): AI Feature #4 — Cohesive Batch Style & Look Matching

### Story V2-7.1: Reference Style Extractor & Curated Look Library
- **Business Goal:** Extract tonal curve, split-toning, matte lift, and film grain signature from any reference photo and ship curated looks (`Vintage Warm Film`, `Portra Pastel`, `Kodak Gold`, `Classic Chrome`, `Nordic Matte`, `Editorial B&W`, `Cinematic`).
- **Out of Scope:** Normalize-Then-Stylize batch runner.
- **FR Links:** `FR-220`
- **Acceptance Criteria:**
  - **Given** any reference `CGImage`, **When** `ReferenceStyleExtractor.extract` runs, **Then** it outputs a serializable `StyleSignature` mapping to `EditRecipe` curves, HSL, color grading, and grain.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Style/ReferenceStyleExtractor.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Style/StyleSignature.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Style/CuratedLooks.swift`.
  - **Contracts:** `ReferenceStyleExtractor.extract(from cgImage: CGImage) async throws -> StyleSignature`, `CuratedLooks.all: [StyleSignature]`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/StyleSignatureTests.swift`, `Packages/DarkLabAI/Tests/DarkLabAITests/ReferenceStyleExtractorTests.swift`.

### Story V2-7.2: Normalize-Then-Stylize Batch Engine & Skin-Tone Protection
- **Business Goal:** Normalize per-photo exposure/WB before applying the shared style grade, with optional Vision skin-mask protection against vintage color casts.
- **Out of Scope:** Series Grid UI.
- **FR Links:** `FR-221`, `FR-222`
- **Acceptance Criteria:**
  - **Given** 2 photos (+1.5 EV and -1.0 EV) and `Vintage Warm Film` with `protectSkinTones = true`, **When** `StyleApplier.apply` runs, **Then** both converge on consistent exposure/mood while skin masks attenuate orange/green cast.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Style/StyleApplier.swift`.
  - **Contracts:** `StyleApplier.apply(style: StyleSignature, to base: EditRecipe, normalizedStats: OKLabStats, intensity: Float, protectSkin: Bool) -> EditRecipe`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/StyleApplierTests.swift`.

### Story V2-7.3: Batch Style Match & Series Grid Preview UI
- **Business Goal:** Provide Curated Looks + "Match Reference Photo" picker, `Style Intensity`, `Protect Skin Tones` toggle, and Series Grid live preview.
- **Out of Scope:** Smart AI Batch Crop.
- **FR Links:** `FR-220`, `FR-222`
- **Acceptance Criteria:**
  - **Given** a selected batch, **When** toggling `Protect Skin Tones` or picking a reference photo, **Then** the Series Grid updates live and commits editable recipes.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabMac/Views/StyleMatchSheet.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/State/StyleMatchViewModel.swift`.
  - **Contracts:** `StyleMatchViewModel.applyStyle(_ style: StyleSignature, intensity: Float, protectSkin: Bool)`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/StyleMatchViewModelTests.swift`.

---

## Epic V2-8 (`P1`): AI Feature #5 — Uniform Aspect-Ratio Smart AI Batch Crop

### Story V2-8.1: On-Device Saliency, Face/Group & Horizon Detector
- **Business Goal:** Detect primary subject saliency, face/eye-line/group bounding boxes, and horizon tilt angle locally via Apple Vision.
- **Out of Scope:** Crop rectangle solver.
- **FR Links:** `FR-223`, `FR-224`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a tilted landscape or group portrait `CGImage`, **When** `CropAnchorDetector.detect` runs, **Then** it returns normalized `[0, 1]` subject, face boxes, and horizon angle in degrees.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Crop/CropAnchorDetector.swift`, `Packages/DarkLabCore/Sources/DarkLabCore/Crop/CropAnchors.swift`.
  - **Contracts:** `CropAnchorDetector.detect(in cgImage: CGImage) async throws -> CropAnchors`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/CropAnchorDetectorTests.swift`.

### Story V2-8.2: Pure `SmartCropSolver` (Zero Face Clipping & Inscribed Rotation)
- **Business Goal:** Solve the optimal crop rectangle for a chosen uniform aspect ratio and composition rule with zero face clipping and zero black rotation corners.
- **Out of Scope:** Interactive review strip UI.
- **FR Links:** `FR-223`, `FR-224`
- **Acceptance Criteria:**
  - **Given** a `16:9` photo with 2 faces and `4:5` target aspect ratio + `straighten = 3°`, **When** `SmartCropSolver.solve` runs, **Then** the resulting `cropRect` has exact `4:5` ratio, contains 100% of face boxes, and lies inside the inscribed rotated bounds.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Crop/SmartCropSolver.swift`.
  - **Contracts:** `SmartCropSolver.solve(anchors: CropAnchors, imageAspect: Double, targetAspect: Double, rule: CompositionRule) -> CropSettings`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/SmartCropSolverTests.swift` (aspect ratio precision, zero face clipping, inscribed bounds after rotation).

### Story V2-8.3: Interactive Batch Crop Review Strip UI
- **Business Goal:** Display all auto-cropped thumbnails side by side with Aspect Ratio / Composition Rule controls and per-photo drag nudge.
- **Out of Scope:** Super Resolution.
- **FR Links:** `FR-225`
- **Acceptance Criteria:**
  - **Given** 6 auto-cropped photos in the review strip, **When** nudging photo #3, **Then** only photo #3's `cropRect` updates while preserving the exact uniform aspect ratio.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabMac/Views/BatchCropSheet.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/State/BatchCropViewModel.swift`.
  - **Contracts:** `BatchCropViewModel.nudge(assetId: String, delta: CGSize)` and `commitAll() async`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/BatchCropViewModelTests.swift`.

---

## Epic V2-9 (`P1`): AI Feature #7 — On-Device AI Super Resolution & A4/A3 Print-Ready Pipeline + Packaging

### Story V2-9.1: On-Demand CoreML `ModelPackManager` with SHA-256 Verification
- **Business Goal:** Manage bundled core models and optional on-demand `.mlpackage` Super Resolution downloads with atomic SHA-256 verification.
- **Out of Scope:** Tiled SR inference.
- **FR Links:** `FR-229`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a model pack manifest with expected SHA-256, **When** a downloaded archive fails checksum, **Then** activation is rejected and no corrupted model is stored.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/Models/ModelPackManager.swift`, `Packages/DarkLabAI/Sources/DarkLabAI/Models/ModelPackManifest.swift`.
  - **Contracts:** `ModelPackManager.install(pack: ModelPackDescriptor, from localArchiveURL: URL) async throws`, `isInstalled(_ id: String) -> Bool`, `remove(_ id: String) throws`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/ModelPackManagerTests.swift` (valid SHA-256 install, mismatch rejection, removal).

### Story V2-9.2: Tiled On-Device CoreML Super Resolution (2x/4x) & Halo Cleanup
- **Business Goal:** Upscale cropped smartphone photos 2x or 4x on Apple Neural Engine / Metal using `512×512` Hann-blended tiles under `1.5 GB` peak RAM.
- **Out of Scope:** Print DPI UI.
- **FR Links:** `FR-226`, `NFR-203`, `NFR-204`
- **Acceptance Criteria:**
  - **Given** a `1200×1600` cropped input and `scale = 2`, **When** `TiledSuperResEngine.upscale` runs, **Then** output is `2400×3200` with smooth Hann overlap blending and zero tile boundary seams.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabAI/Sources/DarkLabAI/SuperRes/TiledSuperResEngine.swift`, `Packages/DarkLabAI/Sources/DarkLabAI/SuperRes/TileBlender.swift`.
  - **Contracts:** `TileBlender.hannWeights(tileSize: Int, overlap: Int) -> [Float]`, `TiledSuperResEngine.upscale(_ image: CIImage, scale: UpscaleFactor, deSmartphone: Bool) async throws -> CIImage`.
  - **Unit Tests:** `Packages/DarkLabAI/Tests/DarkLabAITests/TiledSuperResEngineTests.swift` (exact output dimensions, Hann weight sum-to-1 invariant, fallback deterministic Lanczos+dehalo path when optional model absent).

### Story V2-9.3: A4 / A3 Print Readiness Engine, 1:1 Split Loupe & ICC Export
- **Business Goal:** Compute post-crop effective DPI for A4/A3/A2/10×15cm targets, recommend AI Super-Res, apply Matte/Glossy sharpening + organic grain, and export ICC-managed files or save back to Photos.
- **Out of Scope:** DMG installer packaging.
- **FR Links:** `FR-227`, `FR-228`
- **Acceptance Criteria:**
  - **Given** a `1500×2121` crop targeting `A3 300 DPI` (`3508×4961`), **When** `PrintMath.evaluate` runs, **Then** effective DPI is `128`, readiness is `.needsUpscale`, and recommended factor is `4x` (or `2x` at `256 DPI` warning).
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Packages/DarkLabCore/Sources/DarkLabCore/Print/PrintMath.swift`, `Packages/DarkLabRender/Sources/DarkLabRender/Export/PrintExporter.swift`, `Apps/DarkLabMac/Sources/DarkLabMac/Views/PrintExportSheet.swift`.
  - **Contracts:** `PrintMath.evaluate(croppedSize: PixelSize, target: PrintTarget) -> PrintReadinessReport`, `PrintExporter.export(_ image: CIImage, recipe: EditRecipe, profile: OutputColorProfile, media: PrintMediaType, to url: URL) throws`.
  - **Unit Tests:** `Packages/DarkLabCore/Tests/DarkLabCoreTests/PrintMathTests.swift`, `Packages/DarkLabRender/Tests/DarkLabRenderTests/PrintExporterTests.swift`.

### Story V2-9.4: macOS Packaging, Photos Editing Extension & Release Monday Workflow
- **Business Goal:** Package DarkLab v2 as a signed macOS `.dmg` with `PHContentEditingController` Photos Extension, local DMG build script, and Release Monday CI.
- **Out of Scope:** iPadOS/iOS App Store submission.
- **FR Links:** `FR-206`, `FR-230`
- **Acceptance Criteria:**
  - **Given** `Apps/DarkLabMac` + Photos Extension target, **When** running the local macOS build script, **Then** `DarkLab.app` (embedding `DarkLabPhotosExtension.appex`) and `DarkLab.dmg` build cleanly with PhotoKit TCC usage descriptions.
- **Cost-Effective Implementation Blueprint:**
  - **Target Files:** `Apps/DarkLabMac/Sources/DarkLabPhotosExtension/PhotosExtensionController.swift`, `Apps/DarkLabMac/Resources/Info.plist`, `scripts/build-macos-dmg.sh`, `.github/workflows/installer.yml`.
  - **Contracts:** `PhotosExtensionController: NSObject, PHContentEditingController`.
  - **Unit Tests:** `Apps/DarkLabMac/Tests/DarkLabMacTests/PhotosExtensionControllerTests.swift`.
