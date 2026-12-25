import CoreGraphics
import CoreImage
import DarkLabCore
import Foundation
@preconcurrency import Vision

public enum SemanticMaskGenerator {
    public static func generateMask(for kind: SemanticMaskKind, in cgImage: CGImage) -> CIImage? {
        let ext = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        switch kind {
        case .subject:
            return foregroundMask(cgImage, extent: ext)
        case .background:
            guard let fg = foregroundMask(cgImage, extent: ext) else { return nil }
            return CIFilter(name: "CIColorInvert", parameters: [kCIInputImageKey: fg])?.outputImage?.cropped(to: ext)
        case .skin:
            return faceOvalMask(cgImage, extent: ext)
        case .sky:
            return topGradientMask(extent: ext)
        case .linearGradient, .radialGradient:
            return topGradientMask(extent: ext)
        }
    }

    private static func foregroundMask(_ cgImage: CGImage, extent: CGRect) -> CIImage? {
        let req = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let obs = req.results?.first,
              let pb = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) else {
            return centerEllipticalFallback(extent: extent)
        }
        return CIImage(cvPixelBuffer: pb).cropped(to: extent)
    }

    private static func faceOvalMask(_ cgImage: CGImage, extent: CGRect) -> CIImage? {
        let req = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let face = req.results?.first else { return nil }
        let b = face.boundingBox
        let cx = b.midX * extent.width
        let cy = b.midY * extent.height
        let r = max(b.width * extent.width, b.height * extent.height) * 0.55
        guard let f = CIFilter(name: "CIRadialGradient") else { return nil }
        f.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        f.setValue(r * 0.5, forKey: "inputRadius0")
        f.setValue(r, forKey: "inputRadius1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.clear, forKey: "inputColor1")
        return f.outputImage?.cropped(to: extent)
    }

    private static func topGradientMask(extent: CGRect) -> CIImage? {
        guard let f = CIFilter(name: "CILinearGradient") else { return nil }
        f.setValue(CIVector(x: 0, y: extent.height), forKey: "inputPoint0")
        f.setValue(CIVector(x: 0, y: extent.height * 0.45), forKey: "inputPoint1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.clear, forKey: "inputColor1")
        return f.outputImage?.cropped(to: extent)
    }

    private static func centerEllipticalFallback(extent: CGRect) -> CIImage? {
        guard let f = CIFilter(name: "CIRadialGradient") else { return nil }
        f.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: "inputCenter")
        f.setValue(min(extent.width, extent.height) * 0.2, forKey: "inputRadius0")
        f.setValue(min(extent.width, extent.height) * 0.48, forKey: "inputRadius1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.clear, forKey: "inputColor1")
        return f.outputImage?.cropped(to: extent)
    }
}
