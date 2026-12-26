import CryptoKit
import Photos
import XCTest
@testable import DarkLabCore
@testable import DarkLabPhotos

private final class MockPhotoCommitter: PhotoAssetCommitting, @unchecked Sendable {
    var committedIds: [String] = []
    var failId: String?

    func commit(session: LoadedEditingSession, renderedJPEGData: Data, recipe: EditRecipe) async throws {
        if session.assetId == failId {
            throw AssetEditingSaveError.commitFailed("Mock failure")
        }
        committedIds.append(session.assetId)
    }
}

final class DarkLabPhotosTests: XCTestCase {
    func testAdjustmentDataCodecRoundTripAndExternalDetection() throws {
        var recipe = EditRecipe.identity
        recipe.tone.exposure = 0.65
        recipe.filmGrain = FilmGrainPreset.portra400Fine.settings
        let adj = try AdjustmentDataCodec.encode(recipe)
        XCTAssertTrue(AdjustmentDataCodec.canHandle(adj))
        let decoded = try AdjustmentDataCodec.decode(adj)
        XCTAssertEqual(decoded, recipe)

        let foreign = PHAdjustmentData(formatIdentifier: "com.apple.photos", formatVersion: "1.0", data: Data([1, 2, 3]))
        XCTAssertFalse(AdjustmentDataCodec.canHandle(foreign))
        XCTAssertThrowsError(try AdjustmentDataCodec.decode(foreign))
        let (_, hasExternal) = AssetEditingLoader.extractRecipe(from: foreign)
        XCTAssertTrue(hasExternal)
    }

    func testBatchSaveCoordinatorHandlesPartialFailure() async {
        let s1 = LoadedEditingSession(assetId: "a1", displaySizeImageURL: nil, fullSizeImageURL: nil, recipe: .identity, hasExternalEdits: false)
        let s2 = LoadedEditingSession(assetId: "a2", displaySizeImageURL: nil, fullSizeImageURL: nil, recipe: .identity, hasExternalEdits: false)
        let committer = MockPhotoCommitter()
        committer.failId = "a2"
        let items = [
            BatchSaveItem(session: s1, renderedData: Data([1]), recipe: .identity),
            BatchSaveItem(session: s2, renderedData: Data([2]), recipe: .identity)
        ]
        let summary = await BatchSaveCoordinator.run(items: items, committer: committer)
        XCTAssertEqual(summary.succeededIds, ["a1"])
        XCTAssertEqual(summary.failedIds.keys.sorted(), ["a2"])
    }

    func testLocalFolderSourceAndSidecarPreserveOriginal() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-local-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let imgURL = dir.appendingPathComponent("sample.jpg")
        let bytes = Data("fake-jpeg-bytes".utf8)
        try bytes.write(to: imgURL)
        let hashBefore = SHA256.hash(data: try Data(contentsOf: imgURL))

        var recipe = EditRecipe.identity
        recipe.wb.temp = 6200
        try SidecarRecipeStore.save(recipe, for: imgURL)
        let loaded = try SidecarRecipeStore.load(for: imgURL)
        XCTAssertEqual(loaded, recipe)

        let scanned = try LocalFolderSource.scan(folderURL: dir)
        XCTAssertEqual(scanned.count, 1)
        XCTAssertTrue(scanned.first?.hasDarkLabEdits == true)
        let hashAfter = SHA256.hash(data: try Data(contentsOf: imgURL))
        XCTAssertEqual(hashBefore, hashAfter)
    }

    func testAnalysisCacheStore500RowsSpeedAndInvalidation() throws {
        let dbURL = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-cache-\(UUID().uuidString)/cache.sqlite")
        defer { try? FileManager.default.removeItem(at: dbURL.deletingLastPathComponent()) }
        let store = try AnalysisCacheStore(databaseURL: dbURL)

        for i in 0..<500 {
            let rec = CachedPhotoAnalysis(assetId: "asset-\(i)", modificationTimestamp: 1000.0, metrics: PhotoQualityMetrics(sharpnessScore: 0.8), sceneCategory: .portrait)
            try store.upsert(rec)
        }
        let hit = try store.fetch(assetId: "asset-42", modificationTimestamp: 1000.0)
        XCTAssertNotNil(hit)
        let stale = try store.fetch(assetId: "asset-42", modificationTimestamp: 2000.0)
        XCTAssertNil(stale)

        let t0 = CFAbsoluteTimeGetCurrent()
        let all = try store.fetchAll()
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        XCTAssertEqual(all.count, 500)
        XCTAssertLessThan(elapsedMs, 100.0)
    }

    func testEditHistoryStorePersistsAcrossDatabaseReopenAndUniqueCopyURL() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-history-db-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("edit-history.sqlite")

        var r = EditRecipe.identity
        r.tone.exposure = 0.75
        var stack = EditHistoryStack(initial: .identity, label: "Original")
        stack.push(r, label: "Exposure")
        let doc = AssetEditDocument(recipe: r, history: stack, snapshots: [EditSnapshot(name: "Bright", recipe: r)])

        do {
            let store1 = try EditHistoryStore(databaseURL: dbURL)
            try store1.upsert(assetId: "asset-1", document: doc)
        }
        let store2 = try EditHistoryStore(databaseURL: dbURL)
        let fetched = try store2.fetch(assetId: "asset-1")
        XCTAssertEqual(fetched?.recipe, r)
        XCTAssertEqual(fetched?.history.entries.map(\.label), ["Original", "Exposure"])
        XCTAssertEqual(fetched?.snapshots.first?.name, "Bright")

        let imgURL = dir.appendingPathComponent("DSC_001.jpg")
        try Data("orig".utf8).write(to: imgURL)
        try SidecarRecipeStore.saveDocument(doc, for: imgURL)
        let sidecarLoaded = try SidecarRecipeStore.loadDocument(for: imgURL)
        XCTAssertEqual(sidecarLoaded?.history.entries.count, 2)

        let copy1 = SidecarRecipeStore.uniqueEditedCopyURL(for: imgURL, fileExtension: "jpg")
        XCTAssertEqual(copy1.lastPathComponent, "DSC_001-edited.jpg")
        try Data("copy1".utf8).write(to: copy1)
        let copy2 = SidecarRecipeStore.uniqueEditedCopyURL(for: imgURL, fileExtension: "jpg")
        XCTAssertEqual(copy2.lastPathComponent, "DSC_001-edited-2.jpg")
    }
}
