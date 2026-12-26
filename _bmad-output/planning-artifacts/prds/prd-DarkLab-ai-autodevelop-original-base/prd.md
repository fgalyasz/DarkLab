# DarkLab v2.5.1 PRD — Original-Based Idempotent AI Auto-Develop

## 1. Summary

Ensure all AI Auto-Develop actions (`AI Auto-Develop`, `AI White Balance`, and `AI Basic Tone`) always evaluate the **Original** unedited image (`loadCGImage`, backed by `PHImageRequestOptionsVersion.unadjusted` for PhotoKit assets) and compute canonical absolute `WhiteBalanceSettings` and/or `ToneSettings` from Original `SceneStats` — idempotent across repeated invocations and unaffected by prior WB/Tone edits — while preserving every AI-independent parameter (`Crop & Geometry`, `Portrait Depth`, `Presence`, `Tone Curve`, `8-Band HSL`, `Color Grading`, `Film Grain`, `Masks`, `Detail`, `Vignette`, `Print Intent`, `Applied Preset`, and non-AI `enabledSections`) bit-for-bit.

## 2. Functional Requirements

- **FR-440 (Original-Based AI Auto-Develop Evaluation):** `runAIAutoDevelopOnSelection`, `runAIWhiteBalanceOnSelection`, and `runAIBasicToneOnSelection` must extract `SceneStats` from the unedited `Original` image (`loadCGImage`, backed by `PHImageRequestOptions.version = .unadjusted` for PhotoKit assets), never from the rendered preview (`loadCurrentRenderedCGImage`).
- **FR-441 (Strict Non-AI Parameter Preservation & Scoped Auto-Enable):** `AIAutoDevelopSolver.solve`, `solveWhiteBalance`, and `solveBasicTone` compute absolute `WhiteBalanceSettings` and/or `ToneSettings` directly from Original `SceneStats` (idempotent on repeated runs or after manual WB/Tone tweaks) and must never mutate `geometry` (Crop), `portraitDepth`, `presence`, `toneCurve`, `hsl`, `colorGrading`, `filmGrain`, `masks`, `detail`, `vignette`, `printIntent`, `appliedPreset`, or non-AI `enabledSections` flags. `runAIAutoDevelopOnSelection` auto-enables only `whiteBalance` and `tone`; `runAIWhiteBalanceOnSelection` only `whiteBalance`; `runAIBasicToneOnSelection` only `tone`.
- **FR-442 (Linear History Compatibility):** Each AI Auto-Develop action continues to record a single atomic entry in `EditHistoryStack` so `Undo` / Action History cleanly restores the previous recipe.

## 3. Non-Goals

- No change to `Tone Match`, `Style Match`, `Smart Crop`, `Presets`, or `WB Eyedropper`, which remain phase-on-phase (`ADR-221`).
- No destructive mutation of original files or Apple Photos originals.
