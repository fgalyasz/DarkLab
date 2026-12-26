import Foundation

public struct UserPreset: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public var name: String
    public var category: String
    public var isBuiltIn: Bool
    public var recipe: EditRecipe
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        category: String = "Custom",
        isBuiltIn: Bool = false,
        recipe: EditRecipe,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.isBuiltIn = isBuiltIn
        self.recipe = recipe
        self.createdAt = createdAt
    }
}

public final class UserPresetStore: Sendable {
    public let fileURL: URL

    public init(directoryURL: URL? = nil) {
        let dir = directoryURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DarkLab", isDirectory: true)
        self.fileURL = dir.appendingPathComponent("presets.json", isDirectory: false)
    }

    public static var builtInPresets: [UserPreset] {
        CuratedLooks.all.enumerated().map { idx, style in
            let recipe = StyleApplier.apply(style: style, to: .identity, intensity: 1.0, protectSkinTones: true)
            let deterministicId = UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", idx + 1)) ?? UUID()
            return UserPreset(
                id: deterministicId,
                name: style.name,
                category: "Curated",
                isBuiltIn: true,
                recipe: recipe
            )
        }
    }

    public func loadUserPresets() -> [UserPreset] {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([UserPreset].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveUserPresets(_ presets: [UserPreset]) throws {
        let customOnly = presets.filter { !$0.isBuiltIn }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(customOnly)
        try data.write(to: fileURL, options: .atomic)
    }
}
