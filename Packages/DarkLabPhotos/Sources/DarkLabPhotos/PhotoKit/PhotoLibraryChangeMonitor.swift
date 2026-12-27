import Foundation
@preconcurrency import Photos

public protocol PhotoLibraryChangeObserving: AnyObject, Sendable {
    var onLibraryChanged: (@Sendable () -> Void)? { get set }
    func start()
    func stop()
}

public final class PhotoLibraryChangeMonitor: NSObject, PHPhotoLibraryChangeObserver, PhotoLibraryChangeObserving, @unchecked Sendable {
    public var onRecentAssetInserted: (@Sendable (PhotoAssetItem) -> Void)?
    public var onLibraryChanged: (@Sendable () -> Void)?
    private var isRegistered = false

    public override init() {
        super.init()
    }

    public func start() {
        guard !isRegistered else { return }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        PHPhotoLibrary.shared().register(self)
        isRegistered = true
    }

    public func stop() {
        guard isRegistered else { return }
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
        isRegistered = false
    }

    public func photoLibraryDidChange(_ changeInstance: PHChange) {
        onLibraryChanged?()
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = 1
        let recent = PHAsset.fetchAssets(with: .image, options: opts)
        guard let asset = recent.firstObject else { return }
        let name = (asset.value(forKey: "filename") as? String) ?? "Tether.HEIC"
        let item = PhotoAssetItem(
            id: asset.localIdentifier,
            filename: name,
            creationDate: asset.creationDate ?? Date(),
            modificationDate: asset.modificationDate ?? Date(),
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            isFavorite: asset.isFavorite,
            isProRAW: name.lowercased().hasSuffix(".dng"),
            isHEIC: name.lowercased().hasSuffix(".heic"),
            isLivePhoto: asset.mediaSubtypes.contains(.photoLive),
            isInCloud: false,
            hasDarkLabEdits: false
        )
        onRecentAssetInserted?(item)
    }
}
