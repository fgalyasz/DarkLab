# PRD: DarkLab Standalone Straighten & Interactive Horizon Level Tool (v2.6.0)

## Problem Statement
In DarkLab `v2.5.3`, Straighten (`straightenAngle`) lives inside the `Crop & Geometry` section. Toggling `Crop & Geometry` off disables both Crop and Straighten together, resetting Geometry wipes `straightenAngle`, and there is no dedicated Straighten mode, spirit-level alignment grid, drag-to-level reference line tool, or standalone AI Auto-Level action on the Develop canvas.

## Target Release
- **Version:** `v2.6.0`
- **Track:** Feature (`docs/pdlc.md`)
- **Platform:** macOS 15+ (`DarkLabCore`, `DarkLabRender`, `DarkLabAI`, `Apps/DarkLabMac`)

## Functional Requirements

- **FR-446 (Independent Straighten Section & Backward-Compatible Recipe):**
  Add `DevelopSection.straighten` (`"Straighten"`), `SectionToggles.straighten` (default `true` on legacy JSON decode), `EditActionKind.straighten`, and `RecipeGroup.straighten`. Toggling `Straighten` off bypasses straightening while preserving `Crop & Geometry` (`cropRect`, `aspectRatioPreset`, perspective, `rotation90`, flips), and toggling `Crop & Geometry` off keeps `Straighten` active.

- **FR-447 (Decoupled Geometry & Straighten Render Pipeline):**
  Update `GeometryStage.apply(_:geometry:applyStraighten:applyCropAndTransform:)` and `RenderPipeline.render` so orientation/perspective/crop and straighten execute independently based on `enabledSections.geometry` and `enabledSections.straighten`. Use consistent corner-free inscribed scaling (`StraightenMath.inscribedScale`) whenever `straightenAngle` is non-zero so no black triangles appear and toggling Crop mode causes zero zoom jump.

- **FR-448 (Pure `StraightenMath` Leveling Engine):**
  Provide `StraightenMath` in `DarkLabCore` (`Foundation` + `CoreGraphics` only) for angle clamping (`-45°...+45°`), `0.1°` rounding, inscribed scale calculation, and `referenceLineDeltaDegrees(from:to:minimumLength:)` supporting both near-horizontal horizon drags and near-vertical edge drags invariant to drag direction.

- **FR-449 (On-Device Vision Horizon Auto-Level):**
  Add `HorizonStraightenDetector` in `DarkLabAI` using `VNDetectHorizonRequest` to compute an auto-level angle (`±25°` clamped, `0.1°` rounded) without modifying `cropRect`, orientation, or non-straighten parameters.

- **FR-450 (Dedicated Straighten Inspector Card, Toolbar Toggle & Shortcut):**
  Add a dedicated `Straighten` card above `Crop & Geometry` in `InspectorView` with its own section switch, `AI` Auto-Level button, `Level Tool` toggle, `-0.5°` / `+0.5°` nudge buttons, independent `Reset`, and live `-45°...+45°` `Angle` slider (double-click resets to `0.0°`), plus a Develop toolbar `Straighten` toggle and `L` keyboard shortcut. `Crop & Geometry` Reset preserves `straightenAngle`.

- **FR-451 (Interactive Canvas `StraightenOverlayView` & Linear History):**
  Show `StraightenOverlayView` on the Develop canvas when `isStraightenMode` or `isAdjustingStraightenSlider` is active and `enabledSections.straighten` is true. Render a spirit-level alignment grid and center crosshair, support crosshair drag-to-level reference lines with live delta angle badge, and provide a floating Straighten HUD (`Auto`, `Reset`, `Done`, inline angle slider) committing discrete `EditActionKind.straighten` steps to linear history.

## Out of Scope
- Freehand perspective keystone handles on canvas (perspective remains slider-driven in `Crop & Geometry`).
- Multi-segment horizon stitching.
