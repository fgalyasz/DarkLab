import DarkLabCore
import Foundation

public struct BatchSaveItem: @unchecked Sendable {
    public let session: LoadedEditingSession
    public let renderedData: Data
    public let recipe: EditRecipe
    public let document: AssetEditDocument?

    public init(
        session: LoadedEditingSession,
        renderedData: Data,
        recipe: EditRecipe,
        document: AssetEditDocument? = nil
    ) {
        self.session = session
        self.renderedData = renderedData
        self.recipe = recipe
        self.document = document
    }
}

public struct BatchSaveProgress: Equatable, Sendable {
    public let completed: Int
    public let total: Int
    public var fraction: Double { total > 0 ? Double(completed) / Double(total) : 1.0 }

    public init(completed: Int, total: Int) {
        self.completed = completed
        self.total = total
    }
}

public struct BatchSaveSummary: Equatable, Sendable {
    public let succeededIds: [String]
    public let failedIds: [String: String]

    public init(succeededIds: [String], failedIds: [String: String]) {
        self.succeededIds = succeededIds
        self.failedIds = failedIds
    }
}

public enum BatchSaveCoordinator {
    public static func run(
        items: [BatchSaveItem],
        committer: PhotoAssetCommitting = AssetEditingSaver.shared,
        onProgress: (@Sendable (BatchSaveProgress) -> Void)? = nil
    ) async -> BatchSaveSummary {
        var succeeded: [String] = []
        var failed: [String: String] = [:]
        let total = items.count
        for (idx, item) in items.enumerated() {
            if Task.isCancelled { break }
            do {
                if let doc = item.document, let saver = committer as? AssetEditingSaver {
                    try await saver.commitDocument(session: item.session, renderedJPEGData: item.renderedData, document: doc)
                } else {
                    try await committer.commit(session: item.session, renderedJPEGData: item.renderedData, recipe: item.recipe)
                }
                succeeded.append(item.session.assetId)
            } catch {
                failed[item.session.assetId] = error.localizedDescription
            }
            onProgress?(BatchSaveProgress(completed: idx + 1, total: total))
        }
        return BatchSaveSummary(succeededIds: succeeded, failedIds: failed)
    }
}
