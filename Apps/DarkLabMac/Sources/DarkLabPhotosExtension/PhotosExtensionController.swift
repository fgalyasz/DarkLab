import AppKit
@preconcurrency import CoreImage
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import Foundation
@preconcurrency import Photos
@preconcurrency import PhotosUI

public enum PhotosExtensionProcessor {
    public static func canHandle(_ adjustmentData: PHAdjustmentData) -> Bool {
        AdjustmentDataCodec.canHandle(adjustmentData)
    }

    public static func decodeDocument(from adjustmentData: PHAdjustmentData?) -> AssetEditDocument {
        guard let data = adjustmentData, canHandle(data),
              let decoded = try? AdjustmentDataCodec.decodeDocument(data) else {
            return AssetEditDocument()
        }
        return decoded
    }

    public static func decodeRecipe(from adjustmentData: PHAdjustmentData?) -> EditRecipe {
        decodeDocument(from: adjustmentData).recipe
    }

    public static func applyAndEncode(
        inputImage: CIImage,
        recipe: EditRecipe,
        existingDocument: AssetEditDocument = AssetEditDocument()
    ) throws -> (jpegData: Data, adjustmentData: PHAdjustmentData) {
        let jpeg = try PrintExporter.renderData(inputImage, recipe: recipe, format: .jpeg, quality: 0.94)
        var doc = existingDocument
        doc.recipe = recipe
        doc.history.push(recipe, label: "Photos Extension Edit", actionKind: .adjustment)
        doc.updatedAt = Date()
        let adj = try AdjustmentDataCodec.encodeDocument(doc)
        return (jpeg, adj)
    }
}

public final class PhotosExtensionController: NSViewController, PHContentEditingController {
    private var input: PHContentEditingInput?
    private var baseDocument: AssetEditDocument = AssetEditDocument()
    public private(set) var recipe: EditRecipe = .identity

    public var shouldShowCancelConfirmation: Bool {
        recipe != .identity
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 320))
    }

    public func canHandle(_ adjustmentData: PHAdjustmentData) -> Bool {
        PhotosExtensionProcessor.canHandle(adjustmentData)
    }

    public func startContentEditing(with contentEditingInput: PHContentEditingInput, placeholderImage: NSImage) {
        input = contentEditingInput
        baseDocument = PhotosExtensionProcessor.decodeDocument(from: contentEditingInput.adjustmentData)
        recipe = baseDocument.recipe
    }

    public func finishContentEditing(completionHandler: @escaping (PHContentEditingOutput?) -> Void) {
        guard let input else {
            completionHandler(nil)
            return
        }
        let output = PHContentEditingOutput(contentEditingInput: input)
        let currentRecipe = recipe
        let currentDoc = baseDocument
        let fullURL = input.fullSizeImageURL
        nonisolated(unsafe) let handler = completionHandler
        nonisolated(unsafe) let out = output
        DispatchQueue.global(qos: .userInitiated).async {
            guard let url = fullURL,
                  let ci = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]),
                  let (jpeg, adj) = try? PhotosExtensionProcessor.applyAndEncode(
                      inputImage: ci,
                      recipe: currentRecipe,
                      existingDocument: currentDoc
                  ) else {
                handler(nil)
                return
            }
            try? jpeg.write(to: out.renderedContentURL, options: .atomic)
            out.adjustmentData = adj
            handler(out)
        }
    }

    public func cancelContentEditing() {
        input = nil
    }
}
