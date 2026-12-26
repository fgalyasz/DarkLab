import DarkLabCore
import Foundation
import Photos

public enum AdjustmentDataError: Error, Equatable, Sendable {
    case unsupportedFormat
    case emptyData
}

public enum AdjustmentDataCodec {
    public static func canHandle(formatIdentifier: String, formatVersion: String) -> Bool {
        guard formatIdentifier == DarkLabBuildInfo.recipeFormatIdentifier else { return false }
        return formatVersion.hasPrefix("2.")
    }

    public static func canHandle(_ adjustmentData: PHAdjustmentData?) -> Bool {
        guard let data = adjustmentData else { return false }
        return canHandle(formatIdentifier: data.formatIdentifier, formatVersion: data.formatVersion)
    }

    public static func encode(_ recipe: EditRecipe) throws -> PHAdjustmentData {
        let jsonData = try RecipeCodec.encode(recipe)
        return PHAdjustmentData(
            formatIdentifier: DarkLabBuildInfo.recipeFormatIdentifier,
            formatVersion: DarkLabBuildInfo.recipeFormatVersion,
            data: jsonData
        )
    }

    public static func decode(_ adjustmentData: PHAdjustmentData) throws -> EditRecipe {
        guard canHandle(adjustmentData) else { throw AdjustmentDataError.unsupportedFormat }
        guard !adjustmentData.data.isEmpty else { throw AdjustmentDataError.emptyData }
        return try RecipeCodec.decode(adjustmentData.data)
    }

    public static func encodeDocument(_ document: AssetEditDocument) throws -> PHAdjustmentData {
        let trimmed = document.trimmedForAdjustmentData()
        let jsonData = try RecipeCodec.encodeDocument(trimmed)
        return PHAdjustmentData(
            formatIdentifier: DarkLabBuildInfo.recipeFormatIdentifier,
            formatVersion: DarkLabBuildInfo.recipeFormatVersion,
            data: jsonData
        )
    }

    public static func decodeDocument(_ adjustmentData: PHAdjustmentData) throws -> AssetEditDocument {
        guard canHandle(adjustmentData) else { throw AdjustmentDataError.unsupportedFormat }
        guard !adjustmentData.data.isEmpty else { throw AdjustmentDataError.emptyData }
        return try RecipeCodec.decodeDocument(adjustmentData.data)
    }
}
