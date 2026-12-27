# PRD: DarkLab v2.7.0 — Develop Zoom Parity, Photomator RGB Histogram, Straighten Alignment, History & Library UX

## Problem Statement
In DarkLab `v2.6.0`, eight UX and accuracy gaps impact everyday editing:
1. Develop zoom percentages do not match Adobe Lightroom/Photoshop or Photomator (`100%` does not render 1 original image pixel = 1 physical display pixel on Retina and 1x displays).
2. The Photos grid has fixed thumbnail sizing instead of user-adjustable size controls and screen-resolution-aware initial column density (5 or 10 columns).
3. The Develop/Tether histogram scales each R/G/B channel independently and overlays a white luminance fill, obscuring true R-G-B channel proportions and lacking a live `R: G: B:` readout.
4. The Straighten tool reference line renders below the mouse cursor due to a double coordinate offset.
5. The History panel header wraps `"History"` across multiple lines and truncates `"Original"` to `"Orig..."`, and the active/latest action row lacks clear persistent highlighting and auto-scroll.
6. The Develop bottom filmstrip panel height is fixed at `66 pt` and cannot be resized.
7. The Photos grid does not automatically refresh when new photos arrive in Apple Photos.

## Target Release
- **Version:** `v2.7.0`
- **Track:** Feature (`docs/pdlc.md`)
- **Platform:** macOS 15+ (`DarkLabCore`, `DarkLabRender`, `DarkLabPhotos`, `Apps/DarkLabMac`)

## Functional Requirements

- **FR-452 (Adobe/Photomator-Parity Zoom Math & Full-Resolution Zoom Source):**
  `100%` zoom maps 1 original image pixel to 1 physical screen pixel using original logical pixel dimensions and display `backingScale`. Provide standard zoom stops (`6.25%` to `800%`) and switch to full-resolution `activeOriginalCI` rendering when zoomed beyond preview scale.

- **FR-453 (Photos Grid Thumbnail Size Controls & 5/10 Responsive Initial Columns):**
  Add `-`, slider, and `+` thumbnail size controls in `LibraryGridView` (`2...12` columns per row, persisted in `UserDefaults`). On first launch, default to `5` columns when screen logical width `< 2560 pt` and `10` columns when `>= 2560 pt`.

- **FR-454 (Photomator-Style RGB Histogram & Live RGB Readout):**
  Normalize R, G, and B histogram channels to a shared vertical peak (`HistogramCurveMath`), render a neutral gray triple-overlap base, translucent R/G/B fills, crisp stroked R/G/B contours, and a compact bottom `R: <val>  G: <val>  B: <val>` readout (hovered canvas pixel RGB or image mean RGB fallback).

- **FR-455 (Straighten Tool Cursor Alignment Fix):**
  Bind `StraightenOverlayView` drag gestures to a named canvas coordinate space and clamp coordinates cleanly to `imageRect`, eliminating the double `imageRect.minX`/`minY` offset.

- **FR-456 (History List Latest Action Highlight & Auto-Scroll):**
  Always highlight the active/latest `EditHistoryStack` row (`entry.id == stack.activeEntryId`) with high-contrast warm amber/gold styling and auto-scroll to keep it visible on edits, undo/redo, jump, photo switch, and initial open.

- **FR-457 (Resizable Develop Bottom Filmstrip Panel):**
  Add a draggable resize handle (`NSCursor.resizeUpDown`, double-click to reset) above the Develop bottom filmstrip (`56...240 pt`, default `82 pt`, persisted in `UserDefaults`) with dynamically scaled 4:3 thumbnails.

- **FR-458 (Live Apple Photos Library Auto-Refresh):**
  Notify `StudioViewModel` via `PHPhotoLibraryChangeObserver` (`PhotoLibraryChangeObserving.onLibraryChanged`), app-activation refresh, and a lightweight 15s polling safety net when viewing Apple Photos, performing diff-only updates without disrupting active Develop edits.

- **FR-459 (Clean Two-Row History Panel Header):**
  Redesign `ActionHistoryPanelView` header into a compact two-row layout inside `204 pt` width so `"History"` and `"Original"` never wrap or truncate.

## Out of Scope
- Custom multi-column History panel resizing.
- iCloud shared album push notifications beyond PhotoKit `PHPhotoLibraryChangeObserver`.
