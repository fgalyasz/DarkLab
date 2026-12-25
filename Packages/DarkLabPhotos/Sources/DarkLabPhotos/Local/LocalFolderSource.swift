import Foundation
import ImageIO

public enum LocalFolderSource {
    public static let supportedExtensions: Set<String> = [
        "jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "dng", "cr2", "nef", "arw", "raf"
    ]

    public static func scan(folderURL: URL) throws -> [PhotoAssetItem] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .creationDateKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(at: folderURL, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            return []
        }
        var items: [PhotoAssetItem] = []
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            guard supportedExtensions.contains(ext) else { continue }
            let vals = try? url.resourceValues(forKeys: Set(keys))
            guard vals?.isRegularFile == true else { continue }
            let dims = imageDimensions(at: url)
            let hasSidecar = fm.fileExists(atPath: SidecarRecipeStore.sidecarURL(for: url).path)
            items.append(PhotoAssetItem(
                id: "local:\(url.path)",
                filename: url.lastPathComponent,
                creationDate: vals?.creationDate ?? Date(),
                modificationDate: vals?.contentModificationDate ?? Date(),
                pixelWidth: dims.width,
                pixelHeight: dims.height,
                isProRAW: ["dng", "cr2", "nef", "arw", "raf"].contains(ext),
                isHEIC: ["heic", "heif"].contains(ext),
                hasDarkLabEdits: hasSidecar,
                localURL: url
            ))
        }
        return items.sorted { $0.creationDate > $1.creationDate }
    }

    private static func imageDimensions(at url: URL) -> (width: Int, height: Int) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return (0, 0)
        }
        let w = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        return (w, h)
    }
}
