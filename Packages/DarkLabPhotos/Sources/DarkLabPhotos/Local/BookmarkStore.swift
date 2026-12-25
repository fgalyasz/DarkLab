import Foundation

public enum BookmarkStore {
    private static let key = "darklab.v2.folderBookmarks"

    public static func saveFolder(_ url: URL) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        var list = UserDefaults.standard.array(forKey: key) as? [Data] ?? []
        list.append(data)
        UserDefaults.standard.set(list, forKey: key)
    }

    public static func restoreFolders() -> [URL] {
        let list = UserDefaults.standard.array(forKey: key) as? [Data] ?? []
        return list.compactMap { data in
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else {
                return nil
            }
            _ = url.startAccessingSecurityScopedResource()
            return url
        }
    }
}
