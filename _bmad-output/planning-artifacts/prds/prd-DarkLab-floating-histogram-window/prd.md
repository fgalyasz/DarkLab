# DarkLab v2.8.0 — Photomator-Style Floating Histogram Window PRD

- **Product:** DarkLab v2 (macOS 15+)
- **Track:** Feature
- **Release Target:** `2.8.0`
- **Status:** Approved
- **Decision Log:** `.decision-log.md` (`ADR-230`)

## Problem Statement

Currently, DarkLab renders `HistogramOverlayView` pinned inside `DevelopCanvasContainerView` (`topLeading`), so the user cannot move it away from photo details, drag it onto a second monitor, or toggle/close it quickly like in Photomator.

## Functional Requirements

### FR-460: Borderless Non-Activating Floating Histogram HUD (`NSPanel`)
- In Develop mode, the histogram is presented in an independent floating `NSPanel` (`styleMask: [.borderless, .nonactivatingPanel]`, `level = .floating`, `hidesOnDeactivate = true`, `isMovableByWindowBackground = true`, translucent rounded card with drop shadow).
- Dragging anywhere on the histogram panel moves it freely across the Develop canvas, outside the main window, and onto secondary displays without stealing keyboard focus (`canBecomeKey == false`, `canBecomeMain == false`).
- Hovering over the floating HUD reveals a subtle top-right close button (`×`) that hides the histogram window; double-clicking the HUD resets it to the default top-left canvas position.
- Leaving Develop mode, deactivating the application, or closing the main window hides/closes the floating panel cleanly.

### FR-461: Live Cursor Hover RGB Sync & Deduplication
- `StudioViewModel` holds `hoveredRGB: SampledRGB?` so `DevelopCanvasContainerView` continuous hover sampling drives the floating `NSPanel`'s `FloatingHistogramHUDView` at 60fps.
- When the cursor leaves the image or the active asset clears, `hoveredRGB` resets to `nil` and the readout falls back to image mean `(meanRed, meanGreen, meanBlue)`.
- Remove the pinned `HistogramOverlayView` overlay from `DevelopCanvasContainerView` so it is never duplicated, while keeping `HistogramOverlayView` reusable for `TetherCanvasView`.

### FR-462: Visibility, Position Persistence & Multi-Monitor Clamping
- `StudioViewModel.showHistogramWindow` defaults to `true` and persists in `UserDefaults`.
- User-dragged screen origins (`FloatingWindowOrigin`) persist in `UserDefaults` and are clamped to `visibleScreenFrames` via `FloatingHistogramWindowMath` so disconnecting an external display snaps the panel onto the nearest visible screen.
- When no custom origin is saved, the panel anchors to the top-left of the Develop canvas (`minX + 14`, `maxY - 14 - panelHeight` in AppKit screen coordinates) and follows main window moves/resizes.
- Expose a Develop toolbar `Histogram` toggle (`chart.xyaxis.line`) and `Develop` menu items (`Show/Hide Histogram Window` with `H` shortcut and `Reset Histogram Position`).

## Acceptance Criteria (Given / When / Then)
- **Given** Develop mode is open with default settings, **When** the workspace appears, **Then** the floating histogram HUD appears in the top-left corner of the Develop canvas without stealing focus from the main window.
- **Given** the floating histogram HUD is visible, **When** the user drags it outside the DarkLab window or onto another screen, **Then** it moves freely, persists its origin in `UserDefaults`, and remains clamped to visible screens on restore.
- **Given** the cursor moves over the Develop image, **When** `DevelopCanvasContainerView` samples pixel color, **Then** the floating histogram HUD updates `R: G: B:` live and falls back to mean RGB when leaving the photo.
- **Given** the user clicks `×` on hover, toggles the toolbar `Histogram` button, or presses `H`, **When** toggled off/on, **Then** the floating panel hides/shows immediately and persists across launches.

## Out of Scope
- Resizable histogram window dimensions, separate iPadOS popover implementation, or changing `TetherCanvasView`'s embedded histogram layout.
