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
        if let doc = try? decodeStructuredDocument(data) {
            return doc.recipe
        }
        do {
            return try JSONDecoder().decode(EditRecipe.self, from: data)
        } catch {
            throw RecipeCodecError.invalidJSON
        }
    }

    public static func encodeDocument(_ document: AssetEditDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(document)
    }

    public static func decodeDocument(_ data: Data) throws -> AssetEditDocument {
        guard !data.isEmpty else { throw RecipeCodecError.emptyPayload }
        if let doc = try? decodeStructuredDocument(data) {
            return doc
        }
        let recipe = try decode(data)
        return AssetEditDocument.fromLegacyRecipe(recipe)
    }

    private static func decodeStructuredDocument(_ data: Data) throws -> AssetEditDocument? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              obj["history"] != nil,
              obj["recipe"] != nil else {
            return nil
        }
        return try JSONDecoder().decode(AssetEditDocument.self, from: data)
    }
}
