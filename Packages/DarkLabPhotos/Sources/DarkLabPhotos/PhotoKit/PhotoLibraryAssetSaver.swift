import Foundation
@preconcurrency import Photos

public enum PhotoLibraryAssetSaver {
    public static func saveImageData(
        _ data: Data,
        fileExtension: String,
        albumName: String
    ) async throws -> String {
        let localId = try await performCreation(data: data, fileExtension: fileExtension)
        if !albumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try? await addAsset(localId: localId, toAlbumNamed: albumName)
        }
        return localId
    }

    private static func performCreation(data: Data, fileExtension: String) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            nonisolated(unsafe) var createdId: String?
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let opts = PHAssetResourceCreationOptions()
                opts.originalFilename = "DarkLab_\(Int(Date().timeIntervalSince1970)).\(fileExtension)"
                request.addResource(with: .photo, data: data, options: opts)
                createdId = request.placeholderForCreatedAsset?.localIdentifier
            } completionHandler: { success, error in
                if let error {
                    cont.resume(throwing: error)
                } else if success, let createdId {
                    cont.resume(returning: createdId)
                } else {
                    cont.resume(throwing: NSError(domain: "DarkLabPhotos", code: -1))
                }
            }
        }
    }

    private static func addAsset(localId: String, toAlbumNamed name: String) async throws {
        let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var target: PHAssetCollection?
        existing.enumerateObjects { col, _, stop in
            if col.localizedTitle == name {
                target = col
                stop.pointee = true
            }
        }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil)
        guard let asset = assets.firstObject else { return }
        try await PHPhotoLibrary.shared().performChanges {
            if let target {
                PHAssetCollectionChangeRequest(for: target)?.addAssets([asset] as NSArray)
            } else {
                let create = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
                create.addAssets([asset] as NSArray)
            }
        }
    }
}
