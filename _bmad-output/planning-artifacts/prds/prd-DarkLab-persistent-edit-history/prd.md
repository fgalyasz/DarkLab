# PRD — DarkLab v2.3: Persistent Per-Photo Edit History & Non-Destructive Save Options

**Product:** DarkLab (macOS 15+ native Swift 6 / Metal / Core Image / PhotoKit)  
**Baseline:** `prd-DarkLab-develop-pro` (`v2.2.1`)  
**Scope:** Persist every photo's step-by-step edit history (`EditHistoryStack`) and named snapshots (`[EditSnapshot]`) automatically across sessions and iCloud Photos, while strictly preserving original photos non-destructively and prompting on Save whether to update non-destructively or save as a new copy.

---

## Functional Requirements

- **FR-420 (`AssetEditDocument` Envelope):**
  - Introduce `AssetEditDocument` (`version`, `recipe`, `history`, `snapshots`, `updatedAt`) in `DarkLabCore`.
  - Support backward-compatible decoding of legacy raw `EditRecipe` JSON payloads via `RecipeCodec.decodeDocument(_:)` and `AssetEditDocument.fromLegacyRecipe(_:)`.
- **FR-421 (Automatic Per-Step Local Persistence):**
  - Persist `AssetEditDocument` automatically into a SQLite3 WAL store (`EditHistoryStore` at `Application Support/DarkLab/edit-history.sqlite`) — and atomically into `.darklab-edit.json` sidecar files for local folder assets without ever modifying the original image file — on every committed adjustment, undo/redo/jump, snapshot mutation, batch edit, photo switch, and app termination.
- **FR-422 (Apple Photos `PHAdjustmentData` Envelope & 512 KB Guard):**
  - Embed the full `AssetEditDocument` in `PHContentEditingOutput.adjustmentData` during non-destructive Apple Photos saves (`Save` / `Save All`), trimming oldest non-pinned steps if needed (`<= 512 KB`) while always preserving `Original`, the active cursor, recent steps, and all snapshots.
- **FR-423 (Automatic Reload & Reconciliation on Open):**
  - On `openAsset`, flush any pending history on the outgoing photo, then reconcile `EditHistoryStore`, sidecar, and Apple Photos `PHAdjustmentData` (when `!hasExternalEdits`) by `updatedAt` and richer step history, restoring `recipe`, `EditHistoryStack` + cursor, and `[EditSnapshot]`.
- **FR-424 (Auto-Save Status Indicator):**
  - Display a subtle `Auto-saved` status indicator in `ActionHistoryPanelView` when per-step persistence succeeds.
- **FR-425 (Non-Destructive Save Options Dialog):**
  - Never overwrite original photo files. On `Save` / `Cmd+S`, `SaveOptionsSheet` prompts the user to choose between:
    1. **Update Photo (Non-Destructive):** reversible Apple Photos edit / `.darklab-edit.json` sidecar (original untouched).
    2. **Save as New Copy:** creates a new `PHAsset` in Apple Photos or writes `<stem>-edited.jpg` (collision-safe) alongside the untouched original.
  - Provide a `"Remember my choice"` option (`UserDefaults`) and a menu action to reset the prompt preference.

---

## Non-Functional Requirements
- **NFR-420:** Per-step SQLite upsert completes in `< 5 ms` off the critical render path.
- **NFR-421:** Original photo files (both local and Apple Photos masters) remain byte-for-byte untouched across all develop, auto-save, and save operations.
- **NFR-422:** `>= 95%` deterministic unit test coverage across `DarkLabCoreTests`, `DarkLabPhotosTests`, and `DarkLabMacTests`.
