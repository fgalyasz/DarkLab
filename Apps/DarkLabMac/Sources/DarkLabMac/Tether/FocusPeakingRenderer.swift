import CoreImage
import CoreImage.CIFilterBuiltins
import DarkLabRender
import Foundation

public enum FocusPeakingColor: String, Sendable, CaseIterable {
    case red
    case yellow
    case cyan

    var ciColor: CIColor {
        switch self {
        case .red: return CIColor(red: 1.0, green: 0.18, blue: 0.18, alpha: 0.9)
        case .yellow: return CIColor(red: 1.0, green: 0.85, blue: 0.15, alpha: 0.9)
        case .cyan: return CIColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 0.9)
        }
    }
}

public enum FocusPeakingRenderer {
    public static func renderOverlay(
        on image: CIImage,
        focusPeaking: Bool,
        peakingColor: FocusPeakingColor,
        zebraHighlights: Bool
    ) -> CIImage {
        var result = image
        if focusPeaking {
            result = applyPeaking(to: result, color: peakingColor)
        }
        if zebraHighlights {
            result = applyZebra(to: result)
        }
        return result
    }

    private static func applyPeaking(to image: CIImage, color: FocusPeakingColor) -> CIImage {
        let edges = CIFilter.edges()
        edges.inputImage = image
        edges.intensity = 6.5
        guard let edgeOut = edges.outputImage else { return image }
        let mask = edgeOut.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0.45, y: 0.45, z: 0.45, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: -0.22)
        ])
        let tint = CIImage(color: color.ciColor).cropped(to: image.extent)
        return tint.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: mask
        ])
    }

    private static func applyZebra(to image: CIImage) -> CIImage {
        let mask = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 4.0, y: 4.0, z: 4.0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: -11.4)
        ])
        let stripes = CIFilter.stripesGenerator()
        stripes.color0 = CIColor(red: 1, green: 0.2, blue: 0.2, alpha: 0.65)
        stripes.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        stripes.width = 6
        guard let stripeImg = stripes.outputImage?.transformed(by: CGAffineTransform(rotationAngle: .pi / 4)).cropped(to: image.extent) else {
            return image
        }
        return stripeImg.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: image,
            kCIInputMaskImageKey: mask
        ])
    }
}
