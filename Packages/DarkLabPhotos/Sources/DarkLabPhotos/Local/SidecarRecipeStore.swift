import DarkLabCore
import Foundation

public enum SidecarRecipeStore {
    public static func sidecarURL(for imageURL: URL) -> URL {
        imageURL.appendingPathExtension("darklab-edit.json")
    }

    public static func load(for imageURL: URL) throws -> EditRecipe? {
        let url = sidecarURL(for: imageURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try RecipeCodec.decode(data)
    }

    public static func save(_ recipe: EditRecipe, for imageURL: URL) throws {
        let data = try RecipeCodec.encode(recipe)
        try data.write(to: sidecarURL(for: imageURL), options: .atomic)
    }

    public static func loadDocument(for imageURL: URL) throws -> AssetEditDocument? {
        let url = sidecarURL(for: imageURL)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        return try RecipeCodec.decodeDocument(data)
    }

    public static func saveDocument(_ document: AssetEditDocument, for imageURL: URL) throws {
        let data = try RecipeCodec.encodeDocument(document)
        try data.write(to: sidecarURL(for: imageURL), options: .atomic)
    }

    public static func uniqueEditedCopyURL(for imageURL: URL, fileExtension: String = "jpg") -> URL {
        let dir = imageURL.deletingLastPathComponent()
        let stem = imageURL.deletingPathExtension().lastPathComponent
        let first = dir.appendingPathComponent("\(stem)-edited.\(fileExtension)")
        if !FileManager.default.fileExists(atPath: first.path) {
            return first
        }
        var index = 2
        while true {
            let candidate = dir.appendingPathComponent("\(stem)-edited-\(index).\(fileExtension)")
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }
}
