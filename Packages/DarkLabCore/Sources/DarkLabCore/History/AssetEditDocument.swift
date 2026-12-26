import Foundation

public struct AssetEditDocument: Codable, Equatable, Sendable {
    public var version: String
    public var recipe: EditRecipe
    public var history: EditHistoryStack
    public var snapshots: [EditSnapshot]
    public var updatedAt: Date

    public init(
        version: String = DarkLabBuildInfo.recipeFormatVersion,
        recipe: EditRecipe = .identity,
        history: EditHistoryStack = EditHistoryStack(initial: .identity, label: "Original"),
        snapshots: [EditSnapshot] = [],
        updatedAt: Date = Date()
    ) {
        self.version = version
        self.recipe = recipe
        self.history = history
        self.snapshots = snapshots
        self.updatedAt = updatedAt
    }

    public static func fromLegacyRecipe(_ recipe: EditRecipe, updatedAt: Date = Date()) -> AssetEditDocument {
        var stack = EditHistoryStack(initial: .identity, label: "Original")
        if recipe != .identity {
            stack.push(recipe, label: "Saved Edits")
        }
        return AssetEditDocument(
            version: DarkLabBuildInfo.recipeFormatVersion,
            recipe: recipe,
            history: stack,
            snapshots: [],
            updatedAt: updatedAt
        )
    }

    public func trimmedForAdjustmentData(maxBytes: Int = 512 * 1024) -> AssetEditDocument {
        var copy = self
        var limit = copy.history.entries.count
        while limit >= 2, (try? RecipeCodec.encodeDocument(copy).count) ?? 0 > maxBytes {
            limit = max(2, limit / 2)
            copy.history = copy.history.trimmed(maxEntries: limit)
            if limit == 2 { break }
        }
        return copy
    }
}
