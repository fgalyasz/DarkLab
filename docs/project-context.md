# DarkLab project context

DarkLab v2 is a native Apple-ecosystem photo studio (macOS 15+ first, shared Swift Packages for future iPadOS/iOS) built for enthusiast iPhone and Apple Photos photographers who want Lightroom Classic precision inside a Photomator-fast app, powered by 100% on-device AI.

## Language

- Chat with Ferenc: Hungarian.
- Code, PRDs, architecture, GitHub issues, and commits: English.

## Product decisions already made (2026-12-25)

- **Apple Photos-first + Optional Local Folder Mode:** Native non-destructive read & save-back via `PhotoKit` (`PHContentEditingInput` / `PHContentEditingOutput` + `PHAdjustmentData`), plus optional local folder editing with `.darklab-edit.json` sidecars.
- **Streamlined 3-Surface Studio:** Library/Photos Browser, Develop & AI Magic Studio, and Save Back / Print & Export. No mandatory `.darklab` catalog import, no Adobe `.lrcat` import, and no `Map`, `Book`, `Slideshow`, or `Web` modules.
- **Stack:** Swift 6, SwiftUI, Metal / Core Image (16-bit linear `RGBAh`), PhotoKit, Vision, CoreML (Apple Neural Engine).
- **100% On-Device AI:** Zero cloud uploads or server inference. Smart AI Culling, AI Auto-Develop ("De-Smartphone"), Semantic Target-Aware Batch Tone Matching, Cohesive Batch Style Matching, Uniform Aspect-Ratio Smart AI Batch Crop, Organic Film Grain, and Tiled AI Super Resolution for A4/A3 300 DPI printing.

## Engineering constraints

- Clean Swift 6 (`Sendable`), no docstrings, no long comments.
- Functions stay at or under ten lines. One task per function.
- No nested classes/structs or nested functions.
- `DarkLabCore` imports zero UI or Apple-framework rendering/PhotoKit modules.
- New domain/render/AI/photos modules target at least 95% line coverage with deterministic positive and negative unit tests.
- **Model & PDLC optimization:** Always create PRDs, architecture notes, epics/stories, and documentation with the best available frontier planning model (`Gemini 4 Neon` / `Carbon`). Optimize implementation for cost-effective models (`Gemini 4 Hydrogen` / `Orchestrator`) via Cost-Effective Implementation Blueprints in every story.

## Where the plan lives

- Process: `docs/pdlc.md`
- PRD (v2): `_bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/prd.md`
- Architecture (v2): `_bmad-output/planning-artifacts/architecture.md`
- Epics (v2): `_bmad-output/planning-artifacts/epics.md`
- Board: https://github.com/users/fgalyasz/projects/11 (`docs/pdlc/project.json`)

## Current code on main

`main` currently holds the v1 Python/PyQt6 codebase, which remains green in CI until Story `V2-1.1` archives it into `legacy-v1/` and scaffolds the Swift 6 multi-package workspace.
