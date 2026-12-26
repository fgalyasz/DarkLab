import AppKit
import Foundation
@preconcurrency import Photos

public protocol PhotoLibraryProviding: Sendable {
    func authorizationState() -> PhotoPermissionState
    func requestAuthorization() async -> PhotoPermissionState
    func fetchCollections() async -> [PhotoCollectionItem]
    func fetchAssets(in collectionId: String) async -> [PhotoAssetItem]
    func loadThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage?
    func loadOriginalThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage?
}

public extension PhotoLibraryProviding {
    func loadOriginalThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? {
        await loadThumbnail(for: assetId, targetSize: targetSize)
    }
}

public final class PhotoLibraryRepository: PhotoLibraryProviding, @unchecked Sendable {
    public static let shared = PhotoLibraryRepository()
    private let imageManager = PHCachingImageManager()

    public init() {}

    public func authorizationState() -> PhotoPermissionState {
        mapStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    public func requestAuthorization() async -> PhotoPermissionState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return mapStatus(status)
    }

    public func fetchCollections() async -> [PhotoCollectionItem] {
        let auth = authorizationState()
        guard auth == .authorized || auth == .limited else { return [] }
        return await Task.detached(priority: .userInitiated) {
            self.smartCollections() + self.userAlbums()
        }.value
    }

    public func fetchAssets(in collectionId: String) async -> [PhotoAssetItem] {
        let auth = authorizationState()
        guard auth == .authorized || auth == .limited else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let collections = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [collectionId], options: nil)
            guard let collection = collections.firstObject else { return [] }
            let opts = PHFetchOptions()
            opts.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
            opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            opts.fetchLimit = 250
            let fetch = PHAsset.fetchAssets(in: collection, options: opts)
            return self.collectAssets(from: fetch)
        }.value
    }

    public func loadThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? {
        await requestThumbnail(for: assetId, targetSize: targetSize, version: .current)
    }

    public func loadOriginalThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? {
        await requestThumbnail(for: assetId, targetSize: targetSize, version: .unadjusted)
    }

    private func requestThumbnail(
        for assetId: String,
        targetSize: CGSize,
        version: PHImageRequestOptionsVersion
    ) async -> CGImage? {
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: [assetId], options: nil)
        guard let asset = fetch.firstObject else { return nil }
        return await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.version = version
            opts.deliveryMode = .highQualityFormat
            opts.isNetworkAccessAllowed = true
            opts.resizeMode = .fast
            nonisolated(unsafe) var resumed = false
            imageManager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFill, options: opts) { img, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let hasError = info?[PHImageErrorKey] != nil
                guard !resumed, (cancelled || hasError || !degraded) else { return }
                resumed = true
                cont.resume(returning: img?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            }
        }
    }

    private func smartCollections() -> [PhotoCollectionItem] {
        var result: [PhotoCollectionItem] = []
        let subtypes: [(PHAssetCollectionSubtype, PhotoCollectionKind, String)] = [
            (.smartAlbumUserLibrary, .recents, "Recents"),
            (.smartAlbumFavorites, .favorites, "Favorites"),
            (.smartAlbumBursts, .bursts, "Bursts")
        ]
        for (sub, kind, fallback) in subtypes {
            let res = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: sub, options: nil)
            res.enumerateObjects { col, _, _ in
                let count = PHAsset.fetchAssets(in: col, options: nil).count
                result.append(PhotoCollectionItem(id: col.localIdentifier, title: col.localizedTitle ?? fallback, kind: kind, assetCount: count))
            }
        }
        return result
    }

    private func userAlbums() -> [PhotoCollectionItem] {
        var result: [PhotoCollectionItem] = []
        let res = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        res.enumerateObjects { col, _, _ in
            let count = PHAsset.fetchAssets(in: col, options: nil).count
            result.append(PhotoCollectionItem(id: col.localIdentifier, title: col.localizedTitle ?? "Album", kind: .userAlbum, assetCount: count))
        }
        return result
    }

    private func collectAssets(from fetch: PHFetchResult<PHAsset>) -> [PhotoAssetItem] {
        var items: [PhotoAssetItem] = []
        items.reserveCapacity(fetch.count)
        fetch.enumerateObjects { asset, _, _ in
            let name = (asset.value(forKey: "filename") as? String) ?? "IMG_\(asset.localIdentifier.prefix(6)).HEIC"
            let lower = name.lowercased()
            let isRaw = lower.hasSuffix(".dng") || lower.hasSuffix(".raw") || lower.hasSuffix(".cr2") || lower.hasSuffix(".nef") || lower.hasSuffix(".arw")
            items.append(PhotoAssetItem(
                id: asset.localIdentifier,
                filename: name,
                creationDate: asset.creationDate ?? Date(),
                modificationDate: asset.modificationDate ?? Date(),
                pixelWidth: asset.pixelWidth,
                pixelHeight: asset.pixelHeight,
                isFavorite: asset.isFavorite,
                isProRAW: isRaw,
                isHEIC: lower.hasSuffix(".heic"),
                isLivePhoto: asset.mediaSubtypes.contains(.photoLive),
                isInCloud: false,
                hasDarkLabEdits: false
            ))
        }
        return items
    }

    private func mapStatus(_ status: PHAuthorizationStatus) -> PhotoPermissionState {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .limited: return .limited
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .denied
        }
    }
}
