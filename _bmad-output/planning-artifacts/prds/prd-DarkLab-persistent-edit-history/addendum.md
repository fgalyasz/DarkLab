# Technical Addendum — DarkLab v2.3 Persistent Edit History

## Reconciliation Rule on `openAsset`
1. Load `storeDoc = editHistoryStore?.fetch(assetId:)`.
2. Load `sourceDoc`: `SidecarRecipeStore.loadDocument(for:)` for local files, or `session.document` (when `!session.hasExternalEdits`) for Apple Photos.
3. If both exist, prefer the one with newer `updatedAt`, except when `sourceDoc.history.entries.count <= 2` (`Original` + `Saved Edits`) and `storeDoc.recipe == sourceDoc.recipe` and `storeDoc.history.entries.count > sourceDoc.history.entries.count` (keep the richer step-by-step history).
