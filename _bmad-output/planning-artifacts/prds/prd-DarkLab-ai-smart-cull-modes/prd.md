# DarkLab v2.9.0 — AI Photo Culling of Selected Photos with Strict & Permissive Modes

- **Product:** DarkLab v2 (macOS 15+)
- **Track:** Feature
- **Release Target:** `2.9.0`
- **Status:** Approved
- **Decision Log:** `.decision-log.md` (`ADR-231`)

## Problem Statement

DarkLab's existing Smart Cull analyzes the entire album with a single fixed heuristic and leaves near-duplicates as `MAYBE` without explicit strictness modes or selected-photo targeting. Photographers need to cull a specific selection of photos using on-device AI visual evaluation with two clear modes: a **Strict** mode that filters out every problematic, defective, or poor-quality image, and a **Permissive** mode that keeps the least problematic usable images while strictly keeping only the single best frame from any identical or near-identical burst/duplicate group.

## Functional Requirements

### FR-463: Strict & Permissive AI Culling Policy Engine
- Define `CullStrictnessMode` (`.strict`, `.permissive`) and `CullDefectFlag` (`outOfFocus`, `eyesClosed`, `underexposed`, `overexposed`, `lowContrast`, `poorFraming`, `poorFaceQuality`, `lowOverallQuality`, `duplicateNotBest`).
- Define `CullPolicyThresholds` (`.strict` and `.permissiveSevere`), `CullDefectEvaluator`, and `CullSummary`.
- **Strict Mode:** Filters out (`.reject`) every photo exhibiting any quality defect flag or falling below the strict composite score threshold. Within any identical/similar group, keeps strictly at most 1 defect-free winner; rejects all members if none pass strict quality.
- **Permissive Mode:** Keeps the least problematic usable photos (tolerating minor/borderline warnings while still rejecting severely unusable frames), and within every identical/similar group strictly keeps ONLY the single best photo, rejecting all other members with `.duplicateNotBest` and `duplicateOfId`.

### FR-464: On-Device AI Visual Quality & Time-Independent Similarity Extraction
- Upgrade `CullMetricExtractor` (`DarkLabAI`) with `VNDetectFaceCaptureQualityRequest`, histogram clipping/mean-luminance/p05–p95 contrast metrics, 128-bin pooled L2-normalized `VNGenerateImageFeaturePrintRequest` embeddings, and a deterministic 64-element 4×4 spatial RGBL `visualSignature` fallback.
- Upgrade `BurstGrouper.groupSimilar` (`DarkLabCore`) to cluster both sequential burst frames and time-independent near-identical/duplicate shots using representative + sequential matching with luminance pre-filtering.

### FR-465: Selected-Photos Scope, Instant Mode Switching & Cached Re-Evaluation
- Default AI Culling to the user's selected photos when `>= 2` photos are selected (`CullScope.selected` vs `.all`).
- Cache extracted `CullInput` metrics in `StudioViewModel.cullAnalyzedInputsByAssetId` so switching between `Strict` and `Permissive` re-ranks instantaneously without re-running Vision.
- Persist `cullStrictnessMode` in `UserDefaults`.

### FR-466: Smart Cull Sheet, Photos Grid Cull Results Bar & Non-Destructive Actions
- Upgrade `SmartCullSheet` with scope picker (`Selected (N)` vs `All Photos (M)`), `Strict | Permissive` segmented picker + live description, KPI summary bar, `All / Kept / Filtered Out` filter, thumbnail result rows with group & defect/warning badges, collapsible advanced weights, and non-destructive actions (`Re-Analyze`, `Favorite Keeps`, `'DarkLab Selects' Album`, `Select Filtered Out`, `Apply & Select Keeps`).
- Add a live Cull Results Bar in `LibraryGridView` for instant `Strict | Permissive` switching, `All / Kept / Filtered Out` filtering, quick selection, and `Clear`, plus rejected dimming, `BEST` badge, and defect/warning captions.
- Add `Library` menu items (`AI Cull Selected Photos…` `⇧⌘K`, filter shortcuts, `Clear AI Cull Results`).

## Acceptance Criteria (Given / When / Then)
- **Given** 2 or more photos are selected in the Photos grid, **When** the user opens AI Cull, **Then** the scope defaults to `Selected (N)` and evaluates only those selected photos unless switched to `All Photos`.
- **Given** photos have been analyzed once, **When** the user switches between `Strict` and `Permissive` in `SmartCullSheet` or `LibraryGridView`, **Then** decisions update instantaneously from cached AI metrics without re-running Vision.
- **Given** `Strict` mode is active, **When** a photo has blur, closed eyes, clipping/exposure defects, low contrast, poor framing, poor face quality, or is a non-winning duplicate, **Then** it is marked `.reject` with explicit `CullDefectFlag`s.
- **Given** `Permissive` mode is active on a group of identical or near-identical shots, **When** evaluated, **Then** strictly only the single best photo is kept and every other photo in the group is marked `.reject` with `.duplicateNotBest`.

## Out of Scope
- Deleting or moving original files on disk or in Apple Photos without explicit user export/album actions.
- Cloud-based image quality scoring or external API calls.
