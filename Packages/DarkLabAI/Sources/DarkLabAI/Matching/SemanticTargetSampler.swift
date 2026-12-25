import CoreGraphics
import CoreImage
import DarkLabCore
import DarkLabRender
import Foundation
@preconcurrency import Vision

public enum SemanticTargetSampler {
    public static func sample(cgImage: CGImage, anchor: ToneMatchAnchor) -> OKLabStats {
        let region = targetNormalizedRect(cgImage: cgImage, anchor: anchor)
        let ci = CIImage(cgImage: cgImage)
        let ext = ci.extent
        let cropRect = CGRect(
            x: ext.minX + region.origin.x * ext.width,
            y: ext.minY + region.origin.y * ext.height,
            width: max(region.width * ext.width, 4),
            height: max(region.height * ext.height, 4)
        ).integral
        let cropped = ci.cropped(to: cropRect)
        let scale = min(1.0, 96.0 / max(cropRect.width, cropRect.height))
        let small = cropped.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let sRect = small.extent.integral
        let w = Int(sRect.width), h = Int(sRect.height)
        guard w > 0, h > 0 else { return OKLabStats(meanL: 0.5, meanA: 0, meanB: 0, sampleCount: 0) }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(small, toBitmap: &bytes, rowBytes: w * 4, bounds: sRect, format: .RGBA8, colorSpace: cs)
        return aggregateOKLab(bytes: bytes, pixelCount: w * h)
    }

    private static func targetNormalizedRect(cgImage: CGImage, anchor: ToneMatchAnchor) -> CGRect {
        switch anchor {
        case .skinTones:
            let req = VNDetectFaceRectanglesRequest()
            try? VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([req])
            if let face = req.results?.first?.boundingBox { return face }
            return CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        case .skyFoliage:
            return CGRect(x: 0.0, y: 0.55, width: 1.0, height: 0.45)
        case .globalTone:
            return CGRect(x: 0.05, y: 0.05, width: 0.9, height: 0.9)
        case .customRegion:
            return CGRect(x: 0.30, y: 0.30, width: 0.40, height: 0.40)
        }
    }

    private static func aggregateOKLab(bytes: [UInt8], pixelCount: Int) -> OKLabStats {
        var ls: [Double] = []
        var sumA = 0.0, sumB = 0.0
        ls.reserveCapacity(pixelCount)
        for i in 0..<pixelCount {
            let r = pow(Double(bytes[i * 4]) / 255.0, 2.2)
            let g = pow(Double(bytes[i * 4 + 1]) / 255.0, 2.2)
            let b = pow(Double(bytes[i * 4 + 2]) / 255.0, 2.2)
            let (l, a, bVal) = OKLabMath.linearSRGBToOKLab(r: r, g: g, b: b)
            ls.append(l); sumA += a; sumB += bVal
        }
        ls.sort()
        let lo = ls[ls.count / 10]
        let hi = ls[(ls.count * 9) / 10]
        let meanL = ls.reduce(0, +) / Double(max(ls.count, 1))
        return OKLabStats(meanL: meanL, meanA: sumA / Double(max(ls.count, 1)), meanB: sumB / Double(max(ls.count, 1)), spreadL: hi - lo, sampleCount: ls.count)
    }
}
