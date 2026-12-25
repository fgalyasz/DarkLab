import Foundation

public struct ModelPackDescriptor: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let version: String
    public let sha256: String
    public let sizeMB: Int

    public init(id: String, name: String, version: String, sha256: String, sizeMB: Int) {
        self.id = id
        self.name = name
        self.version = version
        self.sha256 = sha256
        self.sizeMB = sizeMB
    }
}

public enum ModelPackCatalog {
    public static let superRes2x = ModelPackDescriptor(
        id: "darklab-sr-2x",
        name: "On-Device Super Resolution 2x (ANE)",
        version: "2.0.0",
        sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
        sizeMB: 28
    )

    public static let superRes4x = ModelPackDescriptor(
        id: "darklab-sr-4x",
        name: "On-Device Print Super Resolution 4x (A3)",
        version: "2.0.0",
        sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
        sizeMB: 46
    )

    public static let available: [ModelPackDescriptor] = [superRes2x, superRes4x]
}
