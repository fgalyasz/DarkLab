import DarkLabCore
import Foundation

public struct CachedPhotoAnalysis: Codable, Equatable, Sendable {
    public let assetId: String
    public let modificationTimestamp: TimeInterval
    public let metrics: PhotoQualityMetrics
    public let sceneCategory: SceneCategory

    public init(
        assetId: String,
        modificationTimestamp: TimeInterval,
        metrics: PhotoQualityMetrics,
        sceneCategory: SceneCategory = .general
    ) {
        self.assetId = assetId
        self.modificationTimestamp = modificationTimestamp
        self.metrics = metrics
        self.sceneCategory = sceneCategory
    }
}
