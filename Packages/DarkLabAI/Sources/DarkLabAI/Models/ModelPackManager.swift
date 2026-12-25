import CryptoKit
import Foundation

public enum ModelPackError: Error, Equatable, Sendable {
    case sha256Mismatch
    case fileMissing
}

public final class ModelPackManager: @unchecked Sendable {
    public let rootDirectory: URL

    public init(rootDirectory: URL? = nil) {
        self.rootDirectory = rootDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DarkLab/Models", isDirectory: true)
    }

    public func packURL(for id: String) -> URL {
        rootDirectory.appendingPathComponent("\(id).mlpackage", isDirectory: false)
    }

    public func isInstalled(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: packURL(for: id).path)
    }

    public func install(pack: ModelPackDescriptor, from localFileURL: URL) throws {
        guard FileManager.default.fileExists(atPath: localFileURL.path) else {
            throw ModelPackError.fileMissing
        }
        let data = try Data(contentsOf: localFileURL)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest.lowercased() == pack.sha256.lowercased() else {
            throw ModelPackError.sha256Mismatch
        }
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        let dst = packURL(for: pack.id)
        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
        try FileManager.default.copyItem(at: localFileURL, to: dst)
    }

    public func remove(_ id: String) throws {
        let dst = packURL(for: id)
        if FileManager.default.fileExists(atPath: dst.path) {
            try FileManager.default.removeItem(at: dst)
        }
    }
}
