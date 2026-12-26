import DarkLabCore
import Foundation
@preconcurrency import Photos

public enum AssetEditingSaveError: Error, Equatable, Sendable {
    case missingEditingInput
    case assetNotFound
    case commitFailed(String)
}

public protocol PhotoAssetCommitting: Sendable {
    func commit(session: LoadedEditingSession, renderedJPEGData: Data, recipe: EditRecipe) async throws
}

public final class AssetEditingSaver: PhotoAssetCommitting {
    public static let shared = AssetEditingSaver()

    public init() {}

    public func commit(session: LoadedEditingSession, renderedJPEGData: Data, recipe: EditRecipe) async throws {
        try await commitDocument(
            session: session,
            renderedJPEGData: renderedJPEGData,
            document: AssetEditDocument.fromLegacyRecipe(recipe)
        )
    }

    public func commitDocument(session: LoadedEditingSession, renderedJPEGData: Data, document: AssetEditDocument) async throws {
        guard let input = session.editingInput as? PHContentEditingInput else {
            throw AssetEditingSaveError.missingEditingInput
        }
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [session.assetId], options: nil)
        guard let asset = fetch.firstObject else {
            throw AssetEditingSaveError.assetNotFound
        }
        let output = PHContentEditingOutput(contentEditingInput: input)
        output.adjustmentData = try AdjustmentDataCodec.encodeDocument(document)
        try renderedJPEGData.write(to: output.renderedContentURL, options: .atomic)
        try await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetChangeRequest(for: asset)
            req.contentEditingOutput = output
        }
    }
}
