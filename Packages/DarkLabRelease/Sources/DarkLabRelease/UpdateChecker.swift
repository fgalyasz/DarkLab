import Foundation

public struct ReleaseInfo: Equatable, Sendable {
    public let version: String
    public let tag: String
    public let notes: String
    public let dmgURL: URL

    public init(version: String, tag: String, notes: String, dmgURL: URL) {
        self.version = version
        self.tag = tag
        self.notes = notes
        self.dmgURL = dmgURL
    }
}

public enum UpdateCheckError: Error, Equatable, Sendable {
    case networkFailure(String)
    case invalidPayload
    case missingMacAsset
}

public protocol ReleaseDataFetching: Sendable {
    func fetch(url: URL) async throws -> Data
}

public struct URLSessionReleaseFetcher: ReleaseDataFetching {
    public init() {}

    public func fetch(url: URL) async throws -> Data {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("DarkLab-Updater", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        return data
    }
}

public enum UpdateChecker {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/fgalyasz/DarkLab/releases/latest")!

    public static func parsePayload(_ data: Data) throws -> ReleaseInfo {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let ver = SemVer(tag),
              let assets = json["assets"] as? [[String: Any]] else {
            throw UpdateCheckError.invalidPayload
        }
        guard let macAsset = assets.first(where: { ($0["name"] as? String) == "DarkLab.dmg" }),
              let urlStr = macAsset["browser_download_url"] as? String,
              let dmgURL = URL(string: urlStr) else {
            throw UpdateCheckError.missingMacAsset
        }
        let notes = (json["body"] as? String) ?? ""
        return ReleaseInfo(version: ver.string, tag: tag, notes: notes, dmgURL: dmgURL)
    }

    public static func fetchLatest(fetcher: ReleaseDataFetching = URLSessionReleaseFetcher()) async throws -> ReleaseInfo {
        let data: Data
        do {
            data = try await fetcher.fetch(url: latestReleaseURL)
        } catch {
            throw UpdateCheckError.networkFailure(error.localizedDescription)
        }
        return try parsePayload(data)
    }

    public static func shouldOfferUpdate(current: String, latest: ReleaseInfo, skipped: String = "") -> Bool {
        guard let curVer = SemVer(current), let latVer = SemVer(latest.version) else { return false }
        if !skipped.isEmpty && skipped == latest.version { return false }
        return latVer > curVer
    }
}
