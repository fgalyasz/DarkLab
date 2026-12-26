import CoreGraphics
import CoreImage
import Foundation

public enum PixelColorSampler {
    public static func sampleSRGB(
        from image: CIImage,
        normalizedPoint: CGPoint
    ) -> (Double, Double, Double)? {
        let ext = image.extent
        guard ext.width > 0, ext.height > 0 else { return nil }
        let nx = min(max(normalizedPoint.x, 0), 1)
        let ny = min(max(normalizedPoint.y, 0), 1)
        let px = ext.minX + nx * ext.width
        let py = ext.minY + (1.0 - ny) * ext.height
        let sampleRect = CGRect(x: floor(px) - 2, y: floor(py) - 2, width: 5, height: 5).intersection(ext.integral)
        guard sampleRect.width >= 1, sampleRect.height >= 1 else { return nil }
        return readMeanRGB(from: image, rect: sampleRect)
    }

    private static func readMeanRGB(from image: CIImage, rect: CGRect) -> (Double, Double, Double)? {
        let w = Int(rect.width)
        let h = Int(rect.height)
        guard w > 0, h > 0, let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        MetalKernelLibrary.shared.ciContext.render(
            image,
            toBitmap: &bytes,
            rowBytes: w * 4,
            bounds: rect,
            format: .RGBA8,
            colorSpace: cs
        )
        return averageBytes(bytes, pixelCount: w * h)
    }

    private static func averageBytes(_ bytes: [UInt8], pixelCount: Int) -> (Double, Double, Double) {
        var sr = 0.0, sg = 0.0, sb = 0.0
        for i in 0..<pixelCount {
            sr += Double(bytes[i * 4])
            sg += Double(bytes[i * 4 + 1])
            sb += Double(bytes[i * 4 + 2])
        }
        let denom = Double(max(pixelCount, 1)) * 255.0
        return (sr / denom, sg / denom, sb / denom)
    }
}
