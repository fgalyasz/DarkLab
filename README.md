# DarkLab

DarkLab is a free, open-source native macOS photo studio for enthusiast iPhone and Apple ecosystem photographers who want Lightroom Classic precision inside a Photomator-fast app — with non-destructive **Apple Photos round-trip** (`PhotoKit` read & save-back), optional local folders, and **100% on-device AI**.

## Core Capabilities (DarkLab v2)

- **Native Apple Photos Round-Trip:** Browse Apple Photos albums directly, edit non-destructively, and save rendered edits + reversible `PHAdjustmentData` back into Apple Photos (with "Revert to Original" always intact).
- **Lightroom Classic Control at Metal Speed:** 16-bit linear Metal / Core Image pipeline with Tone, Curves, 8-Band HSL, 4-Way Color Grading, Semantic Masks, and **Organic Film Grain**.
- **On-Device AI Magic Between Read & Save:**
  - Smart AI Culling & Best-of-Burst selection
  - AI Auto-Develop ("De-Smartphone" natural camera look)
  - Semantic Target-Aware Batch Tone Matching (Skin Tones, Global, Sky)
  - Cohesive Batch Style & Look Matching (Curated Looks + Match Reference Photo)
  - Uniform Aspect-Ratio Smart AI Batch Crop (zero face clipping)
  - On-Device AI Super Resolution (2x/4x) & A4/A3 300 DPI Print Readiness

| | |
| --- | --- |
| PRD (v2) | [`prd.md`](_bmad-output/planning-artifacts/prds/prd-DarkLab-v2-apple-photos-ai/prd.md) |
| Architecture (v2) | [`architecture.md`](_bmad-output/planning-artifacts/architecture.md) |
| Epics & Stories (v2) | [`epics.md`](_bmad-output/planning-artifacts/epics.md) |
| Process | [`docs/pdlc.md`](docs/pdlc.md) |
| Board | [DarkLab project](https://github.com/users/fgalyasz/projects/11) |

## Transition Status

The v2 planning baseline is committed on `main`. The v1 Python/PyQt6 codebase currently on `main` transitions to `legacy-v1/` in Story `V2-1.1` as the Swift 6 multi-package workspace (`Packages/DarkLabCore`, `DarkLabRender`, `DarkLabAI`, `DarkLabPhotos`, `Apps/DarkLabMac`) is scaffolded.

Until Story `V2-1.1` lands, run the existing v1 suite with:

```bash
python -m unittest discover -s tests
```

## License

MIT. See [LICENSE](LICENSE).
