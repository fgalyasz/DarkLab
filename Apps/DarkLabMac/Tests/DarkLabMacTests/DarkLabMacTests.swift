import AppKit
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import DarkLabTether
import SwiftUI
import XCTest
@testable import DarkLabMac

private final class MutableMockPhotoLibrary: PhotoLibraryProviding, @unchecked Sendable {
    var auth: PhotoPermissionState = .authorized
    var collections: [PhotoCollectionItem] = [PhotoCollectionItem(id: "recents", title: "Recents", kind: .recents, assetCount: 1)]
    var assetsByCollection: [String: [PhotoAssetItem]] = ["recents": [PhotoAssetItem(id: "a1", filename: "IMG_001.HEIC")]]
    func authorizationState() -> PhotoPermissionState { auth }
    func requestAuthorization() async -> PhotoPermissionState { auth }
    func fetchCollections() async -> [PhotoCollectionItem] { collections }
    func fetchAssets(in collectionId: String) async -> [PhotoAssetItem] { assetsByCollection[collectionId] ?? [] }
    func loadThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? { nil }
}

private final class MockLibraryChangeObserver: PhotoLibraryChangeObserving, @unchecked Sendable {
    var onLibraryChanged: (@Sendable () -> Void)?
    private(set) var started = false
    func start() { started = true }
    func stop() { started = false }
    func trigger() { onLibraryChanged?() }
}

private struct MockPhotoLibrary: PhotoLibraryProviding {
    func authorizationState() -> PhotoPermissionState { .notDetermined }
    func requestAuthorization() async -> PhotoPermissionState { .denied }
    func fetchCollections() async -> [PhotoCollectionItem] { [] }
    func fetchAssets(in collectionId: String) async -> [PhotoAssetItem] { [] }
    func loadThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? { nil }
}

@MainActor
final class DarkLabMacTests: XCTestCase {
    func testStudioViewModelDemoShootAutoDevelopAndUndoRedo() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        XCTAssertEqual(vm.assets.count, 6)
        XCTAssertNotNil(vm.activeOriginalCI)
        XCTAssertNotNil(vm.renderedCI)

        let initial = vm.activeRecipe
        await vm.runAIAutoDevelopOnSelection(naturalCamera: true)
        XCTAssertNotEqual(vm.activeRecipe, initial)

        vm.undo()
        XCTAssertEqual(vm.activeRecipe, initial)
        vm.redo()
        XCTAssertNotEqual(vm.activeRecipe, initial)
    }

    func testCopyPasteToMultipleSelectedAssets() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        vm.selectedAssetIds = Set(vm.assets.prefix(3).map(\.id))
        var custom = EditRecipe.identity
        custom.filmGrain = FilmGrainPreset.portra400Fine.settings
        vm.updateRecipe(custom, label: "Grain")
        vm.copyActiveRecipe()
        vm.pasteToSelection()
        for asset in vm.assets.prefix(3) {
            XCTAssertEqual(vm.recipesByAssetId[asset.id]?.filmGrain, FilmGrainPreset.portra400Fine.settings)
        }
    }

    func testUpdateViewModelInitialState() {
        let uvm = UpdateViewModel()
        XCTAssertFalse(uvm.currentVersion.isEmpty)
        XCTAssertFalse(uvm.showUpdateSheet)
    }

    func testRealTimeDevelopSliderUpdatesRenderedPixelsAndRevisionImmediately() async throws {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        XCTAssertEqual(vm.workspaceMode, .develop)

        let rev0 = vm.renderRevision
        let img0 = try XCTUnwrap(vm.renderedCI)
        let bytes0 = try PrintExporter.renderData(img0, recipe: .identity, format: .png)

        var r = vm.activeRecipe
        r.tone.exposure = 0.9
        r.presence.dehaze = 0.5
        r.filmGrain = FilmGrainPreset.portra400Fine.settings
        vm.updateRecipe(r, label: "Live Slider")

        XCTAssertGreaterThan(vm.renderRevision, rev0)
        let img1 = try XCTUnwrap(vm.renderedCI)
        let bytes1 = try PrintExporter.renderData(img1, recipe: .identity, format: .png)
        XCTAssertNotEqual(bytes0, bytes1)
    }

    func testAIAutoDevelopFromDevelopModeTargetsActivePhotoAfterFilmstripSwitch() async throws {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        let photo2 = vm.assets[1]
        await vm.openAsset(photo2, enterDevelop: true)

        let revBefore = vm.renderRevision
        let before2 = vm.recipesByAssetId[photo2.id] ?? .identity
        await vm.runAIAutoDevelopOnSelection(naturalCamera: true)

        XCTAssertGreaterThan(vm.renderRevision, revBefore)
        XCTAssertNotEqual(vm.recipesByAssetId[photo2.id], before2)
        XCTAssertEqual(vm.recipesByAssetId[vm.assets[0].id] ?? .identity, .identity)
    }

    func testSemanticMaskAdditionResolvesMaskAndChangesPixels() async throws {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        let beforeImg = try XCTUnwrap(vm.renderedCI)
        let beforeBytes = try PrintExporter.renderData(beforeImg, recipe: .identity, format: .png)

        vm.addMask(.sky, name: "AI Sky")
        XCTAssertEqual(vm.activeRecipe.masks.count, 1)
        let maskId = try XCTUnwrap(vm.activeRecipe.masks.first?.id)
        XCTAssertNotNil(vm.resolvedMasksByAssetId[vm.assets[0].id]?[maskId])

        let afterImg = try XCTUnwrap(vm.renderedCI)
        let afterBytes = try PrintExporter.renderData(afterImg, recipe: .identity, format: .png)
        XCTAssertNotEqual(beforeBytes, afterBytes)
    }

    func test50ConsecutiveSliderUpdatesCompleteFast() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        let revStart = vm.renderRevision
        var r = EditRecipe.identity
        r.hsl.orange.saturation = 0.25
        r.colorGrading.shadows = ColorWheel(hue: 200, saturation: 0.2, luminance: 0)
        r.filmGrain = FilmGrainPreset.portra400Fine.settings
        r.detail.deSmartphoneHalo = 0.45
        let t0 = CFAbsoluteTimeGetCurrent()
        for i in 1...50 {
            r.tone.exposure = Double(i) * 0.02
            r.presence.dehaze = Double(i) * 0.01
            vm.updateRecipe(r, label: "Drag")
        }
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        XCTAssertEqual(vm.renderRevision, revStart + 50)
        XCTAssertLessThan(elapsedMs, 250.0)
    }

    func testEnsureThumbnailProducesRetinaResolution() async throws {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        let first = try XCTUnwrap(vm.assets.first)
        await vm.ensureThumbnail(for: first)
        let cg = try XCTUnwrap(vm.thumbnails[first.id])
        XCTAssertGreaterThanOrEqual(max(cg.width, cg.height), 400)
    }

    func testTetherMockPortraitAndExposureControls() async {
        let vm = TetherViewModel()
        vm.startMockProCamera()
        await Task.yield()
        await Task.yield()
        XCTAssertEqual(vm.sourceKind, .mockSimulator)
        XCTAssertNotNil(vm.livePreviewCG)

        vm.stepEV(delta: 2)
        XCTAssertEqual(vm.settings.evBiasThirds, 2)

        vm.updateSettings {
            $0.format = .proRAW
            $0.portrait.isEnabled = true
        }
        XCTAssertEqual(vm.settings.format, .heif)
        vm.stepPortraitAperture(delta: -1)
        XCTAssertEqual(vm.settings.portrait.simulatedAperture, 1.8, accuracy: 0.01)
        vm.stopAll()
    }

    func testTetherMockCaptureAddsFilmstripShot() async {
        let vm = TetherViewModel()
        vm.startMockProCamera()
        vm.triggerCapture()
        try? await Task.sleep(for: .milliseconds(250))
        XCTAssertFalse(vm.capturedShots.isEmpty)
        XCTAssertTrue(vm.capturedShots[0].reviewURL.path.contains("DarkLabTetherReview"))
        vm.stopAll()
    }

    func testFocusPeakingAndZebraProduceOverlay() throws {
        let mock = MockTetherCamera()
        let (_, data) = mock.capture(request: TetherCaptureRequest())
        let ci = try XCTUnwrap(CIImage(data: data))
        let out = FocusPeakingRenderer.renderOverlay(on: ci, focusPeaking: true, peakingColor: .red, zebraHighlights: true)
        XCTAssertEqual(out.extent.size, ci.extent.size)
    }

    func testContinuityFallbackTransitionsCleanlyToMockProCamera() {
        let vm = TetherViewModel()
        vm.startContinuityFallback(deviceId: "non-existent-id")
        XCTAssertEqual(vm.sourceKind, .continuityFallback)
        XCTAssertTrue((vm.statusText ?? "").contains("Continuity Camera"))
        vm.startMockProCamera()
        XCTAssertEqual(vm.sourceKind, .mockSimulator)
        vm.stopAll()
    }

    @MainActor
    func testTetherInspectorFitsWithin328WidthWithoutClipping() {
        let vm = TetherViewModel()
        vm.startContinuityFallback(deviceId: "none")
        let continuityHosting = NSHostingView(rootView: TetherInspectorView(tetherVM: vm))
        continuityHosting.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(continuityHosting.fittingSize.width, 328.5)

        vm.startMockProCamera()
        vm.updateSettings {
            $0.exposureMode = .shutterPriority
            $0.whiteBalanceMode = .custom
            $0.portrait.isEnabled = true
        }
        let proHosting = NSHostingView(rootView: TetherInspectorView(tetherVM: vm))
        proHosting.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(proHosting.fittingSize.width, 328.5)
        vm.stopAll()
    }

    @MainActor
    func testStatusToastDoesNotShiftTetherStudioLayoutHeight() {
        let studio = StudioViewModel(photoRepo: MockPhotoLibrary())
        let tether = TetherViewModel()
        tether.statusText = nil
        let h1 = NSHostingView(rootView: TetherStudioView(studioVM: studio, tetherVM: tether).frame(width: 1120, height: 760))
        h1.layoutSubtreeIfNeeded()
        let sizeWithoutToast = h1.fittingSize

        tether.statusText = "Saved IMG_1.HEIC"
        let h2 = NSHostingView(rootView: TetherStudioView(studioVM: studio, tetherVM: tether).frame(width: 1120, height: 760))
        h2.layoutSubtreeIfNeeded()
        XCTAssertEqual(h2.fittingSize, sizeWithoutToast)
    }

    func testZoomPanEyedropperAndGeometryActions() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        vm.zoom100()
        XCTAssertFalse(vm.isFitToWindow)
        XCTAssertEqual(vm.zoomScale, 1.0, accuracy: 0.01)
        vm.setZoom(2.5)
        XCTAssertEqual(vm.zoomScale, 2.5, accuracy: 0.01)
        vm.zoomFit()
        XCTAssertTrue(vm.isFitToWindow)

        vm.rotate90(clockwise: true)
        XCTAssertEqual(vm.activeRecipe.geometry.rotation90, 90)
        vm.flipHorizontal()
        XCTAssertTrue(vm.activeRecipe.geometry.flipHorizontal)
        vm.resetGeometry()
        XCTAssertEqual(vm.activeRecipe.geometry, GeometrySettings())

        vm.isEyedropperActive = true
        vm.applyEyedropper(at: CGPoint(x: 0.5, y: 0.5))
        XCTAssertFalse(vm.isEyedropperActive)
    }

    @MainActor
    func testDevelopInspectorFitsWithin310WidthWithoutClipping() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        vm.addMask(.brush, name: "Brush")
        vm.appendBrushStroke(maskId: vm.activeRecipe.masks[0].id, stroke: MaskBrushStroke(points: [CurvePoint(x: 0.5, y: 0.5)]))
        vm.showMaskOverlay = true
        XCTAssertNotNil(vm.activeMaskOverlayCI)
        let hosting = NSHostingView(rootView: InspectorView(vm: vm))
        hosting.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(hosting.fittingSize.width, 310.5)
    }

    func testPresetsSelectivePasteHistoryJumpSnapshotsAndBatchSave() async {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-vm-presets-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), presetStore: UserPresetStore(directoryURL: tmp))
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        var r = vm.activeRecipe
        r.tone.exposure = 1.0
        r.wb.temp = 6800
        vm.updateRecipe(r, label: "Warm & Bright", recordHistoryNow: true)
        vm.saveCurrentAsPreset(name: "Warm Bright")
        XCTAssertTrue(vm.userPresets.contains(where: { $0.name == "Warm Bright" }))

        vm.updatePresetAmount(0.5)
        XCTAssertEqual(vm.presetAmount, 0.5, accuracy: 0.01)

        vm.createSnapshot(name: "Snap 1")
        let snap = vm.snapshotsByAssetId[vm.assets[0].id]![0]
        vm.resetActiveRecipe()
        vm.restoreSnapshot(snap)
        XCTAssertEqual(vm.activeRecipe.wb.temp, 6800, accuracy: 1)

        vm.copyActiveRecipe()
        vm.selectedAssetIds = [vm.assets[1].id]
        vm.pasteSelectedGroups([.whiteBalance])
        XCTAssertEqual(vm.recipesByAssetId[vm.assets[1].id]?.wb.temp ?? 0, 6800, accuracy: 1)
        XCTAssertEqual(vm.recipesByAssetId[vm.assets[1].id]?.tone.exposure ?? 99, 0, accuracy: 0.001)

        vm.jumpToHistory(index: 0)
        XCTAssertEqual(vm.activeRecipe, .identity)

        await vm.saveAllModified()
        XCTAssertEqual(vm.batchSaveSummary?.succeededIds.count, 1)
    }

    @MainActor
    func testHistoryOriginalFirstSequentialSlidersNeverDroppedAndPortraitFocus() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        XCTAssertEqual(vm.activeHistoryStack.entries.first?.label, "Original")
        XCTAssertFalse(vm.canUndo)

        var r1 = vm.activeRecipe
        r1.tone.exposure = 0.5
        vm.updateRecipe(r1, label: "Exposure", recordHistoryNow: false)

        var r2 = vm.activeRecipe
        r2.tone.contrast = 0.3
        vm.updateRecipe(r2, label: "Contrast", recordHistoryNow: false)
        vm.flushPendingHistory()

        let labels = vm.activeHistoryStack.entries.map(\.label)
        XCTAssertEqual(labels, ["Original", "Exposure", "Contrast"])
        XCTAssertTrue(vm.canUndo)

        vm.undo()
        XCTAssertEqual(vm.activeRecipe.tone.exposure, 0.5, accuracy: 0.001)
        XCTAssertEqual(vm.activeRecipe.tone.contrast, 0.0, accuracy: 0.001)
        XCTAssertTrue(vm.canRedo)

        vm.jumpToHistory(index: 0)
        XCTAssertEqual(vm.activeRecipe, .identity)

        vm.setPortraitFocusPoint(CGPoint(x: 0.25, y: 0.35), recordHistoryNow: true)
        XCTAssertTrue(vm.activeRecipe.portraitDepth.isEnabled)
        XCTAssertEqual(vm.activeRecipe.portraitDepth.focusPointX, 0.25, accuracy: 0.001)
        XCTAssertEqual(vm.activeRecipe.portraitDepth.focusPointY, 0.35, accuracy: 0.001)

        let cursor = EyedropperCursor.makeCursor()
        XCTAssertEqual(cursor.hotSpot, NSPoint(x: 3, y: 20))

        let historyHosting = NSHostingView(rootView: ActionHistoryPanelView(vm: vm))
        historyHosting.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(historyHosting.fittingSize.width, 205.0)
    }

    @MainActor
    func testStepByStepHistoryPersistsReloadsAndPreservesOriginalBytesOnSave() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-persist-vm-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let dbURL = tmpDir.appendingPathComponent("history.sqlite")
        let imgURL = tmpDir.appendingPathComponent("photo.png")
        let ci = CIImage(color: CIColor(red: 0.45, green: 0.50, blue: 0.55, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)
        let originalBytesBefore = try Data(contentsOf: imgURL)

        let store1 = try EditHistoryStore(databaseURL: dbURL)
        let vm1 = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: store1)
        await vm1.selectSource(.localFolder(tmpDir))
        await vm1.openAsset(vm1.assets[0], enterDevelop: true)

        var r1 = vm1.activeRecipe
        r1.tone.exposure = 0.6
        vm1.updateRecipe(r1, label: "Exposure", recordHistoryNow: true)
        var r2 = vm1.activeRecipe
        r2.wb.temp = 6500
        vm1.updateRecipe(r2, label: "WB Temp", recordHistoryNow: true)
        vm1.createSnapshot(name: "Look 1")
        vm1.undo()

        let store2 = try EditHistoryStore(databaseURL: dbURL)
        let vm2 = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: store2)
        await vm2.selectSource(.localFolder(tmpDir))
        await vm2.openAsset(vm2.assets[0], enterDevelop: true)

        XCTAssertEqual(vm2.activeHistoryStack.entries.map(\.label), ["Original", "Exposure", "WB Temp"])
        XCTAssertEqual(vm2.activeHistoryStack.cursor, 1)
        XCTAssertEqual(vm2.activeRecipe.tone.exposure, 0.6, accuracy: 0.001)
        XCTAssertEqual(vm2.snapshotsByAssetId[vm2.assets[0].id]?.first?.name, "Look 1")

        vm2.savePreference = .ask
        vm2.requestSaveActive()
        XCTAssertTrue(vm2.showSaveOptionsSheet)
        vm2.showSaveOptionsSheet = false

        await vm2.saveActive(mode: .saveAsNewCopy)
        let copyURL = tmpDir.appendingPathComponent("photo-edited.jpg")
        XCTAssertTrue(FileManager.default.fileExists(atPath: copyURL.path))
        let originalBytesAfter = try Data(contentsOf: imgURL)
        XCTAssertEqual(originalBytesBefore, originalBytesAfter)
    }

    @MainActor
    func testMultiPhasePipelineBuildsOnPreviousPhaseAndUndoesStepByStep() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-multiphase-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let imgURL = tmpDir.appendingPathComponent("sample.png")
        let ci = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        vm.loadUserPresets()
        await vm.selectSource(.localFolder(tmpDir))
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        var r1 = vm.activeRecipe
        r1.tone.exposure = 0.55
        vm.updateRecipe(r1, label: "Exposure", detail: "+0.55", actionKind: .tone, recordHistoryNow: true)

        await vm.runAIAutoDevelopOnSelection(naturalCamera: true)
        let afterAI = vm.activeRecipe

        await vm.runAIWhiteBalanceOnSelection()
        let afterWB = vm.activeRecipe

        if let preset = vm.userPresets.first {
            vm.applyPreset(preset)
        }
        vm.rotate90(clockwise: true)
        XCTAssertEqual(vm.activeRecipe.geometry.rotation90, 90)
        vm.applyEyedropper(at: CGPoint(x: 0.5, y: 0.5))

        let count = vm.activeHistoryStack.entries.count
        XCTAssertGreaterThanOrEqual(count, 5)
        XCTAssertEqual(vm.activeHistoryStack.entries[0].label, "Original")

        while vm.canUndo {
            vm.undo()
        }
        XCTAssertEqual(vm.activeRecipe, .identity)
        vm.redo()
        XCTAssertEqual(vm.activeRecipe.tone.exposure, 0.55, accuracy: 0.001)
        _ = (afterAI, afterWB)
    }

    @MainActor
    func testPerActionLinearHistoryPersistsAndReopensLosslessly() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-linear-persist-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let dbURL = tmpDir.appendingPathComponent("history.sqlite")
        let imgURL = tmpDir.appendingPathComponent("sample.png")
        let ci = CIImage(color: CIColor(red: 0.35, green: 0.45, blue: 0.60, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)
        let originalBytes = try Data(contentsOf: imgURL)

        let store1 = try EditHistoryStore(databaseURL: dbURL)
        let vm1 = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: store1)
        await vm1.selectSource(.localFolder(tmpDir))
        await vm1.openAsset(vm1.assets[0], enterDevelop: true)

        var r = vm1.activeRecipe
        r.tone.exposure = 0.4; vm1.updateRecipe(r, label: "Exposure", detail: "+0.40", actionKind: .tone, recordHistoryNow: true)
        r.wb.temp = 6100; vm1.updateRecipe(r, label: "WB Temp", detail: "6100 K", actionKind: .whiteBalance, recordHistoryNow: true)
        r.presence.vibrance = 0.25; vm1.updateRecipe(r, label: "Vibrance", detail: "+0.25", actionKind: .presence, recordHistoryNow: true)
        r.filmGrain = FilmGrainPreset.portra400Fine.settings; vm1.updateRecipe(r, label: "Grain", detail: "Portra", actionKind: .filmGrain, recordHistoryNow: true)
        vm1.rotate90(clockwise: true)

        let store2 = try EditHistoryStore(databaseURL: dbURL)
        let vm2 = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: store2)
        await vm2.selectSource(.localFolder(tmpDir))
        await vm2.openAsset(vm2.assets[0], enterDevelop: true)

        XCTAssertEqual(vm2.activeHistoryStack.entries.count, 6)
        XCTAssertEqual(vm2.activeHistoryStack.entries[1].detail, "+0.40")
        XCTAssertEqual(vm2.activeHistoryStack.entries[2].detail, "6100 K")

        for _ in 0..<5 { vm2.undo() }
        XCTAssertEqual(vm2.activeRecipe, .identity)
        XCTAssertEqual(try Data(contentsOf: imgURL), originalBytes)
    }

    @MainActor
    func testPreviewAndCommitRecordsSingleActionWithoutDragSpam() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-preview-commit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let imgURL = tmpDir.appendingPathComponent("sample.png")
        let ci = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.selectSource(.localFolder(tmpDir))
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        for i in 1...20 {
            var r = vm.activeRecipe
            r.tone.exposure = Double(i) * 0.03
            vm.previewRecipe(r)
        }
        XCTAssertEqual(vm.activeHistoryStack.entries.count, 1)

        vm.commitRecipeAction(label: "Exposure", detail: "+0.60", actionKind: .tone)
        XCTAssertEqual(vm.activeHistoryStack.entries.count, 2)
        XCTAssertEqual(vm.activeHistoryStack.entries.last?.detail, "+0.60")

        vm.commitRecipeAction(label: "Exposure", detail: "+0.60", actionKind: .tone)
        XCTAssertEqual(vm.activeHistoryStack.entries.count, 2)
    }

    @MainActor
    func testPerBlockTogglesRecordHistoryUndoRedoAndPresetReversibility() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-toggles-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let imgURL = tmpDir.appendingPathComponent("sample.png")
        let ci = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        vm.loadUserPresets()
        await vm.selectSource(.localFolder(tmpDir))
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        if let preset = vm.userPresets.first {
            vm.applyPreset(preset)
        }
        XCTAssertTrue(vm.activeRecipe.isSectionEnabled(.presets))
        let presetExposure = vm.activeRecipe.tone.exposure

        vm.setSectionEnabled(.presets, false)
        XCTAssertFalse(vm.activeRecipe.isSectionEnabled(.presets))
        XCTAssertEqual(vm.activeRecipe.tone.exposure, 0.0, accuracy: 0.001)
        XCTAssertEqual(vm.activeHistoryStack.entries.last?.label, "Disable Presets")

        vm.setSectionEnabled(.presets, true)
        XCTAssertTrue(vm.activeRecipe.isSectionEnabled(.presets))
        XCTAssertEqual(vm.activeRecipe.tone.exposure, presetExposure, accuracy: 0.001)
        XCTAssertEqual(vm.activeHistoryStack.entries.last?.label, "Enable Presets")

        vm.isCropMode = true
        vm.setSectionEnabled(.geometry, false)
        XCTAssertFalse(vm.isCropMode)

        vm.isEyedropperActive = true
        vm.setSectionEnabled(.whiteBalance, false)
        XCTAssertFalse(vm.isEyedropperActive)

        vm.addMask(.radialGradient, name: "Rad")
        vm.showMaskOverlay = true
        XCTAssertNotNil(vm.activeMaskOverlayCI)
        vm.setSectionEnabled(.masks, false)
        XCTAssertNil(vm.activeMaskOverlayCI)

        vm.undo()
        XCTAssertTrue(vm.activeRecipe.enabledSections.masks)
        XCTAssertNotNil(vm.activeMaskOverlayCI)
    }

    @MainActor
    func testMetalCanvasResizeSyncsDrawableAndPreservesAspectRatio() {
        let view = DarkLabMTKView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), device: nil)
        view.autoResizeDrawable = false
        view.enableSetNeedsDisplay = true
        let win = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        win.contentView = view
        let coord = MetalCanvasView.Coordinator()
        view.delegate = coord

        for size in [CGSize(width: 960, height: 540), CGSize(width: 420, height: 840), CGSize(width: 1100, height: 380)] {
            view.setFrameSize(size)
            let scale = Double(view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0)
            let expectedPx = CanvasViewportMath.pixelDrawableSize(viewSize: size, backingScale: scale)
            XCTAssertEqual(view.drawableSize.width, expectedPx.width, accuracy: 1.0)
            XCTAssertEqual(view.drawableSize.height, expectedPx.height, accuracy: 1.0)
            XCTAssertTrue(view.needsDisplay)
            XCTAssertTrue(coord.needsRedraw(revision: 1, beforeAfter: false, split: 0.5, fit: true, zoom: 1.0, pan: .zero, clipping: false, holdingBefore: false, hasMaskOverlay: false, viewSize: size))
            XCTAssertFalse(coord.needsRedraw(revision: 1, beforeAfter: false, split: 0.5, fit: true, zoom: 1.0, pan: .zero, clipping: false, holdingBefore: false, hasMaskOverlay: false, viewSize: size))
        }
    }

    @MainActor
    func testAIAutoDevelopUsesOriginalImageAndPreservesAllNonAIParameters() async throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-ai-orig-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        let imgURL = tmpDir.appendingPathComponent("sample.png")
        let ci = CIImage(color: CIColor(red: 0.28, green: 0.36, blue: 0.44, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        try PrintExporter.export(ci, recipe: .identity, format: .png, to: imgURL)

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.selectSource(.localFolder(tmpDir))
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        var setup = vm.activeRecipe
        setup.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        setup.geometry.rotation90 = 90
        setup.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.2)
        setup.presence = PresenceSettings(texture: 0.25, clarity: 0.30, dehaze: 0.10, vibrance: 0.15, saturation: -0.05)
        setup.toneCurve = ToneCurveSettings(shadowsLift: 0.05, darks: -0.10, lights: 0.12, highlightsLift: -0.04)
        setup.hsl.orange.luminance = 0.12
        setup.colorGrading.shadows = ColorWheel(hue: 220, saturation: 0.35, luminance: 0)
        setup.filmGrain = FilmGrainPreset.triX400.settings
        setup.masks = [LocalMask(kind: .sky, name: "Sky", exposure: -0.3)]
        setup.detail = DetailSettings(sharpening: 0.35, luminanceNR: 0.1, colorNR: 0.1, deSmartphoneHalo: 0.15)
        setup.vignette = VignetteSettings(amount: -0.25, midpoint: 0.5, feather: 0.6)
        setup.enabledSections.presence = false
        setup.enabledSections.toneCurve = false
        setup.enabledSections.filmGrain = false
        setup.tone.exposure = 1.85
        setup.wb = WhiteBalanceSettings(temp: 8100, tint: 25)
        vm.updateRecipe(setup, label: "Manual Setup", recordHistoryNow: true)

        await vm.runAIAutoDevelopOnSelection()
        let firstAI = vm.activeRecipe

        XCTAssertEqual(firstAI.geometry, setup.geometry)
        XCTAssertEqual(firstAI.portraitDepth, setup.portraitDepth)
        XCTAssertEqual(firstAI.presence, setup.presence)
        XCTAssertEqual(firstAI.toneCurve, setup.toneCurve)
        XCTAssertEqual(firstAI.hsl, setup.hsl)
        XCTAssertEqual(firstAI.colorGrading, setup.colorGrading)
        XCTAssertEqual(firstAI.filmGrain, setup.filmGrain)
        XCTAssertEqual(firstAI.masks, setup.masks)
        XCTAssertEqual(firstAI.detail, setup.detail)
        XCTAssertEqual(firstAI.vignette, setup.vignette)
        XCTAssertFalse(firstAI.enabledSections.presence)
        XCTAssertFalse(firstAI.enabledSections.toneCurve)
        XCTAssertFalse(firstAI.enabledSections.filmGrain)
        XCTAssertTrue(firstAI.enabledSections.whiteBalance)
        XCTAssertTrue(firstAI.enabledSections.tone)

        var mutated = firstAI
        mutated.tone.exposure = -1.9
        mutated.wb = WhiteBalanceSettings(temp: 3200, tint: -30)
        vm.updateRecipe(mutated, label: "Extreme Manual", recordHistoryNow: true)

        await vm.runAIAutoDevelopOnSelection()
        XCTAssertEqual(vm.activeRecipe.wb, firstAI.wb)
        XCTAssertEqual(vm.activeRecipe.tone, firstAI.tone)

        var wbMutated = vm.activeRecipe
        wbMutated.wb.temp = 7400
        vm.updateRecipe(wbMutated, label: "WB Drift", recordHistoryNow: true)
        await vm.runAIWhiteBalanceOnSelection()
        XCTAssertEqual(vm.activeRecipe.wb, firstAI.wb)
        XCTAssertEqual(vm.activeRecipe.tone, firstAI.tone)
        XCTAssertEqual(vm.activeRecipe.presence, setup.presence)

        var toneMutated = vm.activeRecipe
        toneMutated.tone.exposure = -1.4
        vm.updateRecipe(toneMutated, label: "Tone Drift", recordHistoryNow: true)
        await vm.runAIBasicToneOnSelection()
        XCTAssertEqual(vm.activeRecipe.tone, firstAI.tone)
        XCTAssertEqual(vm.activeRecipe.wb, firstAI.wb)
        XCTAssertEqual(vm.activeRecipe.toneCurve, setup.toneCurve)

        vm.undo()
        XCTAssertEqual(vm.activeRecipe.tone.exposure, -1.4, accuracy: 0.001)
    }

    @MainActor
    func testStandaloneStraightenModeReferenceLineNudgeResetAndCropIndependence() async {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)

        vm.isCropMode = true
        XCTAssertTrue(vm.isCropMode)
        vm.isStraightenMode = true
        XCTAssertTrue(vm.isStraightenMode)
        XCTAssertFalse(vm.isCropMode)

        var r = vm.activeRecipe
        r.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        r.geometry.rotation90 = 90
        vm.updateRecipe(r, label: "Crop Setup", recordHistoryNow: true)

        vm.applyStraightenReferenceLine(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 100, y: 90))
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 5.7, accuracy: 0.05)
        XCTAssertEqual(vm.activeHistoryStack.entries.last?.actionKind, .straighten)

        vm.nudgeStraighten(by: 0.5)
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 6.2, accuracy: 0.05)

        vm.setSectionEnabled(.straighten, false)
        XCTAssertFalse(vm.isStraightenMode)
        XCTAssertTrue(vm.activeRecipe.enabledSections.geometry)

        vm.setSectionEnabled(.geometry, false)
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 6.2, accuracy: 0.05)

        vm.resetGeometry()
        XCTAssertEqual(vm.activeRecipe.geometry.cropRect, .full)
        XCTAssertEqual(vm.activeRecipe.geometry.rotation90, 0)
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 6.2, accuracy: 0.05)

        vm.resetStraighten()
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 0.0, accuracy: 1e-6)
        vm.undo()
        XCTAssertEqual(vm.activeRecipe.geometry.straightenAngle, 6.2, accuracy: 0.05)
    }

    @MainActor
    func testZoomParity100PercentFullResAndHistogramOverlayRender() async throws {
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        vm.updateCanvasMetrics(viewSize: CGSize(width: 900, height: 600), backingScale: 2.0)

        let fitZoom = vm.effectiveZoomScale
        XCTAssertGreaterThan(fitZoom, 0.05)
        XCTAssertLessThan(fitZoom, 2.0)

        vm.zoom100()
        XCTAssertFalse(vm.isFitToWindow)
        XCTAssertEqual(vm.effectiveZoomScale, 1.0, accuracy: 0.001)
        vm.zoomIn()
        XCTAssertEqual(vm.zoomScale, 1.5, accuracy: 0.01)
        vm.zoomOut()
        XCTAssertEqual(vm.zoomScale, 1.0, accuracy: 0.01)

        let renderer = ImageRenderer(content: HistogramOverlayView(histogram: vm.histogram, sampledRGB: (40, 37, 31)).preferredColorScheme(.dark))
        renderer.scale = 1.0
        let cg = try XCTUnwrap(renderer.cgImage)
        XCTAssertGreaterThan(cg.width, 200)
        XCTAssertGreaterThan(cg.height, 80)
    }

    @MainActor
    func testLibraryColumnsFirstLaunchFilmstripResizeAndLiveApplePhotosRefresh() async throws {
        let defaults = UserDefaults.standard
        let colsKey = "darklab.v2.libraryColumnsPerRow"
        let filmKey = "darklab.v2.developFilmstripHeight"
        let prevCols = defaults.object(forKey: colsKey)
        let prevFilm = defaults.object(forKey: filmKey)
        defer {
            if let prevCols { defaults.set(prevCols, forKey: colsKey) } else { defaults.removeObject(forKey: colsKey) }
            if let prevFilm { defaults.set(prevFilm, forKey: filmKey) } else { defaults.removeObject(forKey: filmKey) }
        }
        defaults.removeObject(forKey: colsKey)
        defaults.removeObject(forKey: filmKey)

        let vmSmall = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil, screenLogicalWidth: 1728)
        XCTAssertEqual(vmSmall.libraryColumnsPerRow, 5)
        XCTAssertEqual(vmSmall.developFilmstripHeight, DevelopFilmstripMath.defaultHeight, accuracy: 0.1)

        defaults.removeObject(forKey: colsKey)
        let vmWide = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil, screenLogicalWidth: 5120)
        XCTAssertEqual(vmWide.libraryColumnsPerRow, 10)

        vmWide.increaseLibraryThumbnailSize()
        XCTAssertEqual(vmWide.libraryColumnsPerRow, 9)
        vmWide.decreaseLibraryThumbnailSize()
        XCTAssertEqual(vmWide.libraryColumnsPerRow, 10)

        vmWide.setDevelopFilmstripHeight(160)
        XCTAssertEqual(vmWide.developFilmstripHeight, 160, accuracy: 0.1)
        vmWide.resetDevelopFilmstripHeight()
        XCTAssertEqual(vmWide.developFilmstripHeight, DevelopFilmstripMath.defaultHeight, accuracy: 0.1)

        let repo = MutableMockPhotoLibrary()
        let observer = MockLibraryChangeObserver()
        let vmSync = StudioViewModel(photoRepo: repo, editHistoryStore: nil, libraryChangeObserver: observer, screenLogicalWidth: 1728)
        await vmSync.bootstrap()
        XCTAssertTrue(observer.started)
        XCTAssertEqual(vmSync.assets.map(\.id), ["a1"])

        var edited = vmSync.activeRecipe
        edited.tone.exposure = 0.75
        vmSync.updateRecipe(edited, label: "Exposure", recordHistoryNow: true)

        repo.assetsByCollection["recents"] = [
            PhotoAssetItem(id: "a2", filename: "IMG_002.HEIC"),
            PhotoAssetItem(id: "a1", filename: "IMG_001.HEIC")
        ]
        repo.collections = [PhotoCollectionItem(id: "recents", title: "Recents", kind: .recents, assetCount: 2)]
        await vmSync.refreshActiveApplePhotosSource()

        XCTAssertEqual(vmSync.assets.map(\.id), ["a2", "a1"])
        XCTAssertEqual(vmSync.activeAssetId, "a1")
        XCTAssertEqual(vmSync.activeRecipe.tone.exposure, 0.75, accuracy: 0.001)
    }

    @MainActor
    func testFloatingHistogramStatePersistenceAndWindowControllerLifecycle() async throws {
        let defaults = UserDefaults.standard
        let showKey = "darklab.v2.showHistogramWindow"
        let xKey = "darklab.v2.floatingHistogramOriginX"
        let yKey = "darklab.v2.floatingHistogramOriginY"
        let prevShow = defaults.object(forKey: showKey)
        let prevX = defaults.object(forKey: xKey)
        let prevY = defaults.object(forKey: yKey)
        defer {
            if let prevShow { defaults.set(prevShow, forKey: showKey) } else { defaults.removeObject(forKey: showKey) }
            if let prevX { defaults.set(prevX, forKey: xKey) } else { defaults.removeObject(forKey: xKey) }
            if let prevY { defaults.set(prevY, forKey: yKey) } else { defaults.removeObject(forKey: yKey) }
        }
        defaults.removeObject(forKey: showKey)
        defaults.removeObject(forKey: xKey)
        defaults.removeObject(forKey: yKey)

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        XCTAssertTrue(vm.showHistogramWindow)
        vm.toggleHistogramWindow()
        XCTAssertFalse(vm.showHistogramWindow)

        let vmReloaded = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        XCTAssertFalse(vmReloaded.showHistogramWindow)
        vmReloaded.toggleHistogramWindow()
        XCTAssertTrue(vmReloaded.showHistogramWindow)

        vm.hoveredRGB = SampledRGB(red: 170, green: 161, blue: 151)
        await vm.bootstrap()
        await vm.openAsset(vm.assets[0], enterDevelop: true)
        XCTAssertNil(vm.hoveredRGB)

        let canvas = CGRect(x: 100, y: 80, width: 1000, height: 700)
        let screen = CGRect(x: 0, y: 0, width: 1728, height: 1080)
        let controller = FloatingHistogramWindowController()
        controller.sync(vm: vm, isVisible: true, canvasScreenFrame: canvas, visibleScreenFrames: [screen])
        let panel = try XCTUnwrap(controller.panel)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertTrue(panel.isFloatingPanel)
        XCTAssertTrue(panel.hidesOnDeactivate)
        XCTAssertTrue(panel.isMovableByWindowBackground)
        XCTAssertTrue(controller.isVisible)
        let expectedDef = FloatingHistogramWindowMath.defaultOrigin(inCanvasScreenFrame: canvas)
        XCTAssertEqual(panel.frame.origin.x, expectedDef.x, accuracy: 1.0)
        XCTAssertEqual(panel.frame.origin.y, expectedDef.y, accuracy: 1.0)

        vm.setFloatingHistogramOrigin(FloatingWindowOrigin(x: 520, y: 420))
        controller.hide()
        XCTAssertFalse(controller.isVisible)
        controller.sync(vm: vm, isVisible: true, canvasScreenFrame: canvas, visibleScreenFrames: [screen])
        XCTAssertEqual(panel.frame.origin.x, 520, accuracy: 1.0)
        XCTAssertEqual(panel.frame.origin.y, 420, accuracy: 1.0)

        let tokenBefore = vm.histogramPositionResetToken
        vm.resetFloatingHistogramPosition()
        XCTAssertNil(vm.floatingHistogramOrigin)
        XCTAssertEqual(vm.histogramPositionResetToken, tokenBefore + 1)
        controller.sync(vm: vm, isVisible: true, canvasScreenFrame: canvas, visibleScreenFrames: [screen])
        XCTAssertEqual(panel.frame.origin.x, expectedDef.x, accuracy: 1.0)
        XCTAssertEqual(panel.frame.origin.y, expectedDef.y, accuracy: 1.0)

        controller.close()
        XCTAssertNil(controller.panel)
    }

    @MainActor
    func testSmartCullSelectionScopeInstantModeSwitchingAndFiltering() async {
        UserDefaults.standard.removeObject(forKey: "darklab.v2.cullStrictnessMode")
        defer { UserDefaults.standard.removeObject(forKey: "darklab.v2.cullStrictnessMode") }

        let vm = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        await vm.bootstrap()
        XCTAssertGreaterThanOrEqual(vm.assets.count, 4)

        let selected = Array(vm.assets.prefix(4))
        vm.selectedAssetIds = Set(selected.map(\.id))
        XCTAssertEqual(vm.cullTargetAssetsForSelection.count, 4)

        let now = Date()
        let inputs = [
            CullInput(id: selected[0].id, captureDate: now, metrics: PhotoQualityMetrics(sharpnessScore: 0.90, exposureScore: 0.88, framingScore: 0.85, featureVector: [1, 0, 0], contrastScore: 0.78)),
            CullInput(id: selected[1].id, captureDate: now.addingTimeInterval(0.5), metrics: PhotoQualityMetrics(sharpnessScore: 0.75, exposureScore: 0.85, framingScore: 0.80, featureVector: [0.99, 0.03, 0], contrastScore: 0.72)),
            CullInput(id: selected[2].id, captureDate: now.addingTimeInterval(30), metrics: PhotoQualityMetrics(sharpnessScore: 0.30, exposureScore: 0.82, framingScore: 0.76, featureVector: [0, 1, 0], contrastScore: 0.60)),
            CullInput(id: selected[3].id, captureDate: now.addingTimeInterval(60), metrics: PhotoQualityMetrics(sharpnessScore: 0.08, exposureScore: 0.80, framingScore: 0.75, featureVector: [0, 0, 1], contrastScore: 0.50))
        ]

        let strict = CullScorer.rank(inputs, mode: .strict)
        vm.applyCullResults(strict, mode: .strict, analyzedInputs: inputs)
        XCTAssertEqual(vm.cullStrictnessMode, .strict)
        XCTAssertEqual(vm.cullSummary.keptCount, 1)
        XCTAssertEqual(vm.cullSummary.rejectedCount, 3)

        let permissive = vm.rerankCachedCull(mode: .permissive)
        XCTAssertEqual(permissive.count, 4)
        XCTAssertEqual(vm.cullStrictnessMode, .permissive)
        XCTAssertEqual(vm.cullSummary.keptCount, 2)
        XCTAssertEqual(vm.cullSummary.rejectedCount, 2)

        let vmReloaded = StudioViewModel(photoRepo: MockPhotoLibrary(), editHistoryStore: nil)
        XCTAssertEqual(vmReloaded.cullStrictnessMode, .permissive)

        vm.libraryCullFilter = .kept
        XCTAssertEqual(vm.filteredLibraryAssets.count, 2)
        vm.libraryCullFilter = .rejected
        XCTAssertEqual(vm.filteredLibraryAssets.count, 2)
        vm.libraryCullFilter = .all
        XCTAssertEqual(vm.filteredLibraryAssets.count, vm.assets.count)

        vm.selectCulledDecision(.reject)
        XCTAssertEqual(vm.selectedAssetIds.count, 2)
        XCTAssertTrue(vm.selectedAssetIds.contains(selected[1].id))
        XCTAssertTrue(vm.selectedAssetIds.contains(selected[3].id))

        let sheetHost = NSHostingView(rootView: SmartCullSheet(vm: vm))
        sheetHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(sheetHost.fittingSize.width, 400)

        let gridHost = NSHostingView(rootView: LibraryGridView(vm: vm))
        gridHost.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(gridHost.fittingSize.width, 200)

        vm.clearCullResults()
        XCTAssertTrue(vm.cullResultsByAssetId.isEmpty)
        XCTAssertEqual(vm.libraryCullFilter, .all)
    }
}
