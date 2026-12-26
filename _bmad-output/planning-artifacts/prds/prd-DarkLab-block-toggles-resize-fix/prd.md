# DarkLab v2.5.0 PRD — Per-Block Develop On/Off Toggles & Window-Resize Aspect-Ratio Fix

## 1. Summary

Deliver two high-impact Develop studio improvements on macOS 15+:
1. **Per-Block On/Off Toggles (`FR-433`–`FR-437`):** Every Develop adjustment block (`Presets`, `Crop & Geometry`, `Portrait Depth`, `White Balance`, `Basic Tone`, `Presence`, `Tone Curve`, `8-Band HSL Mixer`, `Color Grading`, `Organic Film Grain`, `Local & Semantic Masks`, `Detail & De-Smartphone`, `Vignette`) gains a dedicated header switch. Turning a block off bypasses its rendered visual effect non-destructively while preserving all slider/tool values and recording linear history actions.
2. **Window-Resize Aspect-Ratio Preservation (`FR-438`–`FR-439`):** Fix image stretching/distortion when resizing the DarkLab window by synchronizing `DarkLabMTKView` drawable dimensions to backing pixels (`enableSetNeedsDisplay = true`, `autoResizeDrawable = false`) and computing an aspect-preserving Core Image transform against the actual `drawable.texture` pixel dimensions.

## 2. Functional Requirements

- **FR-433 (Per-Block Toggle Schema):** `EditRecipe` stores `enabledSections: SectionToggles` (all 12 non-depth sections defaulting to `true` with backward-compatible `Codable` decoding) alongside `portraitDepth.isEnabled` (defaulting to `false`), unified through `DevelopSection` (`13` cases) with `isSectionEnabled(_:)` and `setSectionEnabled(_:_:)`.
- **FR-434 (Non-Destructive Stage Bypass):** `RenderPipeline.render` skips each render stage whose section toggle is `false` identically in live Metal preview, histogram calculation, AI phase inputs, Apple Photos save-back, and print/disk export without clearing slider/control values.
- **FR-435 (Reversible Preset Layer):** Applying a preset records `appliedPreset: AppliedPresetState` (`presetId`, `presetName`, `amount`, non-recursive `PresetLayerValues` base and target) inside `EditRecipe`. Toggling `Presets` off restores `base` values (preserving `geometry`, `portraitDepth`, `masks`, and toggle states); toggling `Presets` on restores the blended preset at `amount`.
- **FR-436 (Inspector Header Switches & 310 pt Fit):** Every Develop adjustment card in `InspectorView` renders a compact `.mini` switch in its header. Disabled cards dim and disable inner controls (`<= 310 pt` total inspector width). Portrait Depth's switch is unified into its card header.
- **FR-437 (Linear History & Tool Mode Cleanup):** Every toggle records `"Enable <Block>"` / `"Disable <Block>"` (`"On"` / `"Off"`) in `EditHistoryStack`, invalidates resolved masks when Geometry toggles, and cleans up active interactive tools (`isCropMode`, `isEyedropperActive`, `isPickingPortraitFocus`, mask overlay). Explicit tool actions (`Crop`, `Eyedropper`, `Add Mask`, `AI Auto-Develop`, `AI WB`, `AI Tone`, `Rotate/Flip`) auto-enable their corresponding block.
- **FR-438 (Synchronized Metal Drawable Sizing):** `DarkLabMTKView` (`autoResizeDrawable = false`, `enableSetNeedsDisplay = true`, `isPaused = true`) synchronizes `drawableSize` via `CanvasViewportMath.pixelDrawableSize(viewSize:backingScale:)` across `setFrameSize`, `layout`, `viewDidMoveToWindow`, `viewDidChangeBackingProperties`, `viewDidEndLiveResize`, and SwiftUI `updateNSView` size changes.
- **FR-439 (Aspect-Preserving Render Transform):** `CanvasViewportMath.renderTransform` maps `imageExtent` into `drawable.texture` pixel bounds using `viewSize` and `displayedImageRect`, preserving exact source aspect ratio across arbitrary window resize proportions and keeping Crop/Mask/Portrait/Eyedropper overlays aligned.

## 3. Non-Goals

- No change to `DarkLabTether` live-view SwiftUI `Image(...).aspectRatio(contentMode: .fit)` pipeline.
- No destructive mutation of original files or Apple Photos originals.
