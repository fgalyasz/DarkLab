import DarkLabCore
import Foundation
@preconcurrency import Photos

public enum AssetEditingLoadError: Error, Equatable, Sendable {
    case assetNotFound
    case failedToRequestInput(String)
}

public enum AssetEditingLoader {
    public static func loadEditingSession(
        for assetId: String,
        progress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> LoadedEditingSession {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [assetId], options: nil)
        guard let asset = fetch.firstObject else { throw AssetEditingLoadError.assetNotFound }
        return try await withCheckedThrowingContinuation { cont in
            let opts = PHContentEditingInputRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.canHandleAdjustmentData = { AdjustmentDataCodec.canHandle($0) }
            opts.progressHandler = { val, _ in progress?(val) }
            asset.requestContentEditingInput(with: opts) { input, info in
                guard let input else {
                    let msg = (info[PHContentEditingInputErrorKey] as? Error)?.localizedDescription ?? "Unknown error"
                    cont.resume(throwing: AssetEditingLoadError.failedToRequestInput(msg))
                    return
                }
                let (doc, external) = extractDocument(from: input.adjustmentData)
                cont.resume(returning: LoadedEditingSession(
                    assetId: assetId,
                    displaySizeImageURL: nil,
                    fullSizeImageURL: input.fullSizeImageURL,
                    recipe: doc.recipe,
                    document: doc,
                    hasExternalEdits: external,
                    editingInput: input
                ))
            }
        }
    }

    public static func extractRecipe(from adjustmentData: PHAdjustmentData?) -> (EditRecipe, Bool) {
        let (doc, external) = extractDocument(from: adjustmentData)
        return (doc.recipe, external)
    }

    public static func extractDocument(from adjustmentData: PHAdjustmentData?) -> (AssetEditDocument, Bool) {
        guard let data = adjustmentData else { return (AssetEditDocument(), false) }
        if AdjustmentDataCodec.canHandle(data), let decoded = try? AdjustmentDataCodec.decodeDocument(data) {
            return (decoded, false)
        }
        return (AssetEditDocument(), true)
    }
}
