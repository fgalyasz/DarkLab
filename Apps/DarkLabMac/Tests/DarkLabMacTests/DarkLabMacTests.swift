import DarkLabCore
import DarkLabPhotos
import XCTest
@testable import DarkLabMac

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
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary())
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
        let vm = StudioViewModel(photoRepo: MockPhotoLibrary())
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
}
