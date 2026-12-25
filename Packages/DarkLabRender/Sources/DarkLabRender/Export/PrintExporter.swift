import CoreImage
import DarkLabCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ExportImageFormat: String, CaseIterable, Sendable {
    case jpeg
    case heif
    case tiff
    case png
}

public enum PrintExporterError: Error, Equatable, Sendable {
    case emptyImage
    case encodingFailed
}

public enum PrintExporter {
    public static func renderData(
        _ image: CIImage,
        recipe: EditRecipe,
        format: ExportImageFormat = .jpeg,
        quality: Double = 0.92,
        resolvedMasks: [UUID: CIImage] = [:]
    ) throws -> Data {
        var rendered = RenderPipeline.render(image, recipe: recipe, resolvedMasks: resolvedMasks)
        guard rendered.extent.width > 0, rendered.extent.height > 0 else {
            throw PrintExporterError.emptyImage
        }
        if recipe.printIntent.media == .matte, let f = CIFilter(name: "CISharpenLuminance") {
            f.setValue(rendered, forKey: kCIInputImageKey)
            f.setValue(0.35, forKey: kCIInputSharpnessKey)
            rendered = f.outputImage ?? rendered
        }
        let cs = colorSpace(for: recipe.printIntent.colorProfile)
        let ctx = MetalKernelLibrary.shared.ciContext
        let opts: [CIImageRepresentationOption: Any] = [
            kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: quality
        ]
        switch format {
        case .jpeg:
            guard let d = ctx.jpegRepresentation(of: rendered, colorSpace: cs, options: opts) else { throw PrintExporterError.encodingFailed }
            return d
        case .heif:
            guard let d = ctx.heifRepresentation(of: rendered, format: .RGBA8, colorSpace: cs, options: opts) else { throw PrintExporterError.encodingFailed }
            return d
        case .tiff:
            guard let d = ctx.tiffRepresentation(of: rendered, format: .RGBA16, colorSpace: cs, options: [:]) else { throw PrintExporterError.encodingFailed }
            return d
        case .png:
            guard let d = ctx.pngRepresentation(of: rendered, format: .RGBA8, colorSpace: cs, options: [:]) else { throw PrintExporterError.encodingFailed }
            return d
        }
    }

    public static func export(
        _ image: CIImage,
        recipe: EditRecipe,
        format: ExportImageFormat = .jpeg,
        quality: Double = 0.92,
        to url: URL,
        resolvedMasks: [UUID: CIImage] = [:]
    ) throws {
        let data = try renderData(image, recipe: recipe, format: format, quality: quality, resolvedMasks: resolvedMasks)
        try data.write(to: url, options: .atomic)
    }

    private static func colorSpace(for profile: OutputColorProfile) -> CGColorSpace {
        switch profile {
        case .displayP3: return CGColorSpace(name: CGColorSpace.displayP3)!
        case .sRGB: return CGColorSpace(name: CGColorSpace.sRGB)!
        case .adobeRGB: return CGColorSpace(name: CGColorSpace.adobeRGB1998)!
        }
    }
}
