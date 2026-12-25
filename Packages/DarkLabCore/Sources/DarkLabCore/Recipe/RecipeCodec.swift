import Foundation

public enum RecipeCodecError: Error, Equatable, Sendable {
    case emptyPayload
    case invalidJSON
}

public enum RecipeCodec {
    public static func encode(_ recipe: EditRecipe) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(recipe)
    }

    public static func decode(_ data: Data) throws -> EditRecipe {
        guard !data.isEmpty else { throw RecipeCodecError.emptyPayload }
        do {
            return try JSONDecoder().decode(EditRecipe.self, from: data)
        } catch {
            throw RecipeCodecError.invalidJSON
        }
    }
}
