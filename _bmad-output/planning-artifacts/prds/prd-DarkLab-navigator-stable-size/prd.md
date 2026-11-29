---
title: DarkLab Navigator stable preview size
status: final
created: 2026-11-30
updated: 2026-11-30
extends: prd-DarkLab-2026-10-10
parent_issue: 168
story_issue: 169
---

# PRD: Navigator stable preview size

## 0. Document Purpose

This Fix PRD records the root cause and requirements for preventing the Navigator preview widget (in both Develop and Library modules) from growing on every repaint such as clicking items in the Develop History list.

## 1. Problem Statement & Root Cause

Clicking items in the Develop History list (or repeating any action that repaints the Navigator preview) causes the Navigator image and left panel column to grow progressively larger by `+14px` per repaint.

Root cause:
- Both `DevelopPanel.navigator` (`src/ui/panels/develop_panel.py`) and `LibraryBrowserPanel.navigator` (`src/ui/panels/library_browser_panel.py`) apply CSS chrome (`margin: 6px; border: 1px solid rgb(24, 24, 24);`) while scaling the pixmap to `navigator.size()` (the outer box) instead of `navigator.contentsRect().size()` (the inner paint box).
- Because the label uses default `QSizePolicy.Policy.Preferred` and only `setMinimumHeight(...)` (without a fixed height or `Ignored` horizontal policy), setting a pixmap equal to the outer box increases `sizeHint()` by `2 * (margin + border) = 14px` on every repaint, creating an unbounded layout growth loop.

## 2. Functional Requirements

### FR-120 — Bounded Navigator & Preview Scaling

**Consequences (testable):**
- Repeatedly clicking steps in the Develop History list (or re-rendering previews via sliders, toggles, or photo selection) keeps the Develop Navigator widget size and pixmap dimensions stable — neither width nor height grows across repaints.
- Repeatedly re-rendering the Library Navigator preview (photo selection or Quick Develop tone sliders) keeps the Library Navigator widget size and pixmap dimensions stable.
- Pixmaps painted into `DevelopPanel.navigator`, `DevelopPanel.preview`, `LibraryBrowserPanel.navigator`, and `LibraryBrowserPanel.loupe` scale to `label.contentsRect().size()`, never exceeding the interior bounds of their label.
- Navigator labels use fixed vertical height (`140px` in Develop, `150px` in Library) with `QSizePolicy(Ignored, Fixed)` and `minimumWidth(0)` so pixmap updates never inflate the left panel column; main preview/loupe labels use `QSizePolicy(Ignored, Ignored)` so pixmap updates never block shrinking.
- When the source image is null or the interior content rectangle is smaller than `2x2`, the existing fallback text is displayed without error.

## 3. Non-Goals

- Changing Navigator zoom levels (Fit / Fill / 1:1) or adding pan interaction.
- Changing History recording semantics or left-column default width.

## 4. Open Questions

None.
