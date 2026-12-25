import Foundation
import Photos

public enum PhotosSaveService {
    public static func saveCapturedAsset(
        data: Data,
        fileExtension: String,
        albumName: String
    ) async throws -> String {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            throw NSError(domain: "DarkLabTetherIOS", code: 403, userInfo: [NSLocalizedDescriptionKey: "Apple Photos access denied"])
        }
        let localId = try await createAsset(data: data, fileExtension: fileExtension)
        if !albumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try? await addAsset(localId: localId, toAlbumNamed: albumName)
        }
        return localId
    }

    private static func createAsset(data: Data, fileExtension: String) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            nonisolated(unsafe) var localId: String?
            PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                let opts = PHAssetResourceCreationOptions()
                opts.originalFilename = "DarkLab_\(Int(Date().timeIntervalSince1970)).\(fileExtension)"
                req.addResource(with: .photo, data: data, options: opts)
                localId = req.placeholderForCreatedAsset?.localIdentifier
            } completionHandler: { ok, err in
                if let err {
                    cont.resume(throwing: err)
                } else if ok, let localId {
                    cont.resume(returning: localId)
                } else {
                    cont.resume(throwing: NSError(domain: "DarkLabTetherIOS", code: -1))
                }
            }
        }
    }

    private static func addAsset(localId: String, toAlbumNamed name: String) async throws {
        let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var target: PHAssetCollection?
        albums.enumerateObjects { col, _, stop in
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
                let created = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
                created.addAssets([asset] as NSArray)
            }
        }
    }
}
