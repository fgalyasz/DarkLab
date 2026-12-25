import Foundation

public enum UpdateDownloader {
    public static func downloadDMG(
        from remoteURL: URL,
        to destinationURL: URL? = nil
    ) async throws -> URL {
        let target = destinationURL ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("DarkLab-update-\(UUID().uuidString).dmg")
        let (tempURL, response) = try await URLSession.shared.download(from: remoteURL)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw UpdateCheckError.networkFailure("HTTP \(http.statusCode)")
        }
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
        try FileManager.default.moveItem(at: tempURL, to: target)
        return target
    }
}
