# Agent instructions

Follow [docs/pdlc.md](docs/pdlc.md) for every new product feature and user-visible bugfix. That includes a PRD when the change has product consequences, GitHub issues, and the DarkLab project board.

Speak Hungarian in chat. Use English in code, PRDs, GitHub issues, and commits.

The product baseline is `_bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/prd.md` (and `_bmad-output/planning-artifacts/architecture.md`). Do not widen it into Adobe `.lrcat` catalog compatibility, mandatory `.darklab` catalogs, cloud AI inference, or unused LrC modules (`Map`, `Book`, `Slideshow`, `Web`).

DarkLab v2 targets **macOS 15+ first** on **Swift 6 + SwiftUI + Metal / Core Image + PhotoKit + CoreML / Vision** with shared Swift Packages (`Packages/DarkLabCore`, `DarkLabRender`, `DarkLabAI`, `DarkLabPhotos`, `Apps/DarkLabMac`) structured for future iPadOS/iOS reuse (`Apps/DarkLabIOS`). Keep `DarkLabCore` free of `SwiftUI`, `AppKit`, `UIKit`, and `PhotoKit` imports.

Load the local BMad skills when the PDLC calls for them (`bmad-prd`, `bmad-create-architecture`, `bmad-create-epics-and-stories`). Their outputs are committed under `_bmad-output/`. The skill files themselves stay out of the public repo.

## Model & Execution Optimization Policy

- **PRDs, Architecture, and Documentation:** Always create PRDs, architecture documents, epics/stories, and technical documentation with the best available planning model (`Gemini 4 Neon` / `Gemini 4 Carbon`).
- **Development Optimized for Cost-Effective Models:** Optimize implementation and unit testing for cost-effective models (`Gemini 4 Hydrogen` / `Orchestrator`). Every PRD and Story must specify exact target files (`Packages/DarkLabCore`, `DarkLabRender`, `DarkLabAI`, `DarkLabPhotos`, `Apps/DarkLabMac`), function/protocol contracts (respecting the ≤10-line function limit, Swift 6 `Sendable`, no docstrings/long comments), schema keys, and deterministic unit test targets (`>=95%` line coverage) so cost-effective models can implement each story in one pass.
