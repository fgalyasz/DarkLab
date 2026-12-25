import Foundation
@preconcurrency import Photos

public enum PhotoLibraryActions {
    public static func setFavorites(assetIds: [String], isFavorite: Bool) async throws {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIds, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            fetch.enumerateObjects { asset, _, _ in
                let req = PHAssetChangeRequest(for: asset)
                req.isFavorite = isFavorite
            }
        }
    }

    public static func createAlbum(named title: String, assetIds: [String]) async throws {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIds, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            let albumReq = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            albumReq.addAssets(fetch)
        }
    }

    public static func trashAssets(assetIds: [String]) async throws {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: assetIds, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(fetch)
        }
    }
}
