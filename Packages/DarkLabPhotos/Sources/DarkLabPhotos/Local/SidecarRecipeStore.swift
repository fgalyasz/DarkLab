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
}
