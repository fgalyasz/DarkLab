# DarkLab product PDLC

Every new product feature and every user-visible bugfix follows this path. The agent does not wait to be asked for a PRD, an epic, or a project item. Chat stays Hungarian. Artifacts, code, GitHub, and commit messages stay English.

This repo uses the BMad method as the AI-PDLC. Skills run locally in Google Antigravity. Their outputs are committed here so a reader can follow the product without the skill pack.

## Track

| Track | When | Skip |
| ----- | ---- | ---- |
| Feature | New capability or user-visible change | Nothing below |
| Fix | Bug with a product consequence | Coaching-path PRD. Still write a thin PRD or an investigation plus functional requirements |
| Chore | Typo, refactor with no behavior change, process-only | PRD, GitHub epic, project items |

## Pipeline

1. **Classify.** Feature, fix, or chore. A chore stops after the change.
2. **Plan on the fast path** unless Ferenc asks for the coaching path. Record decisions in the run folder's `.decision-log.md`. **Always use the best available frontier planning model for PRD, architecture, epic/story breakdown, and documentation**, and structure every story so that a **cost-effective model** can implement it in a single deterministic pass.
3. **PRD.** `_bmad-output/planning-artifacts/prds/prd-DarkLab-<slug>/` with `prd.md`, `.decision-log.md`, and `addendum.md` when technical detail does not belong in the PRD. Stable `FR-` ids. The baseline PRD is `prd-DarkLab-v2-apple-photos-ai`.
4. **Architecture when the change needs a new boundary.** Update `_bmad-output/planning-artifacts/architecture.md` instead of inventing a second stack in a story.
5. **Epic, stories, and the GitHub project.** `gh issue create` an `[EPIC]`, then `[STORY]` sub-issues with `--parent`. Link the PRD from the epic. Each `[STORY]` body must include a **Cost-Effective Implementation Blueprint** (target files, function signatures ≤10 lines, schema/recipe keys, and unit test path) so cost-effective coding models need zero guesswork. Add every epic and story to the DarkLab project and set Status to `Todo`. Start of implementation sets `In Progress`. Close sets `Done`. Helper: `./scripts/pdlc-project-item.sh <issue> "Todo"`.
6. **Build.** Optimize execution for cost-effective models (`Gemini 4 Hydrogen` / `Orchestrator`). English names. Domain logic goes in `Packages/DarkLabCore`, `DarkLabRender`, `DarkLabAI`, and `DarkLabPhotos`; `DarkLabCore` never imports SwiftUI, AppKit, UIKit, or PhotoKit. Views stay in `Apps/DarkLabMac` (and future `Apps/DarkLabIOS`).
7. **Unit tests.** New domain, render, AI, and Photos adapter logic at or above 95% line coverage. Positive and negative cases. No timing-sensitive asserts. Run `swift test` across packages (and `python -m unittest discover -s tests` during the pre-V2-1.1 transition).
8. **Review.** Load `bmad-code-review` (`.agents/skills/bmad-code-review/SKILL.md` here, or the same path in the TenPrintSoftware checkout). Review the diff against the story's acceptance criteria and the functional requirements it cites. Fix blockers before commit. A chore skips this step.
9. **Changelog.** User-visible changes get an entry in `CHANGELOG.md`.
10. **Commit, push, and local release build.** One commit for the change after tests pass. For **locally initiated development**, verify all workflow tests and builds locally (`swift test --no-parallel && swift test --package-path Packages/DarkLabTether --parallel && swift build`), include `[skip ci]` in feature/PR commits, squash-merge directly (`gh pr merge --squash --delete-branch`) once local verification and BMad review/QA are green, then produce the local release build (`SKIP_VERSION_BUMP=1 SKIP_FINDER_STYLE=1 ./scripts/build_dmg.sh`), update `/Applications/DarkLab.app`, commit `docs/version.txt` (`Release X.Y.Z [skip ci]`), and publish the GitHub Release locally (`./scripts/ci_publish_github_release.sh`). Reserve `gh run watch --exit-status` for unattended remote runs and official scheduled releases. Close the stories and the epic when the epic's stories are done. Set those project items to `Done`.

## Do not

- Skip the PRD because the change looks obvious.
- Claim Adobe catalog compatibility or pixel-identical Lightroom rendering.
- Commit secrets, catalogs, or photo libraries.
- Force-push `main`.
- Put domain rules in SwiftUI views because the screen is the only caller.
- Rewrite unrelated UI to satisfy style rules.

## References

- Project context: `docs/project-context.md`
- Issue templates: `.github/ISSUE_TEMPLATE/`
- Baseline PRD, architecture, and epics: `_bmad-output/planning-artifacts/`
- Board: https://github.com/users/fgalyasz/projects/11
- Board map, written by the seed script: `docs/pdlc/project.json`

If `gh project` returns Forbidden, refresh token scopes: `gh auth refresh -s project`.
