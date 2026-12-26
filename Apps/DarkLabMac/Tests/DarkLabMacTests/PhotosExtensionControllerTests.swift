import CoreImage
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import Photos
import XCTest
@testable import DarkLabPhotosExtension

@MainActor
final class PhotosExtensionControllerTests: XCTestCase {
    func testCanHandleAndDecodeRecipe() throws {
        let controller = PhotosExtensionController()
        XCTAssertEqual(PhotosExtensionProcessor.decodeRecipe(from: nil), .identity)

        let foreign = PHAdjustmentData(formatIdentifier: "com.apple.photos", formatVersion: "1.0", data: Data("{}".utf8))
        XCTAssertFalse(controller.canHandle(foreign))
        XCTAssertEqual(PhotosExtensionProcessor.decodeRecipe(from: foreign), .identity)

        var recipe = EditRecipe.identity
        recipe.tone.exposure = 0.65
        recipe.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.0)
        let adj = try AdjustmentDataCodec.encode(recipe)
        XCTAssertTrue(controller.canHandle(adj))
        XCTAssertEqual(PhotosExtensionProcessor.decodeRecipe(from: adj), recipe)
    }

    func testApplyAndEncodeRoundTripAndCancelState() throws {
        let input = CIImage(color: CIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        var recipe = EditRecipe.identity
        recipe.wb.temp = 6600
        let (jpeg, adj) = try PhotosExtensionProcessor.applyAndEncode(inputImage: input, recipe: recipe)
        XCTAssertGreaterThan(jpeg.count, 100)
        XCTAssertTrue(PhotosExtensionProcessor.canHandle(adj))
        XCTAssertEqual(PhotosExtensionProcessor.decodeRecipe(from: adj).wb.temp, 6600, accuracy: 0.1)

        let controller = PhotosExtensionController()
        XCTAssertFalse(controller.shouldShowCancelConfirmation)
        controller.cancelContentEditing()
    }
}
