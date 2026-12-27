import CoreImage
import Foundation

public struct RGBHistogram: Equatable, Sendable {
    public let red: [Int]
    public let green: [Int]
    public let blue: [Int]
    public let luminance: [Int]
    public let shadowClippedRatio: Double
    public let highlightClippedRatio: Double
    public let meanRed: Int
    public let meanGreen: Int
    public let meanBlue: Int

    public init(
        red: [Int],
        green: [Int],
        blue: [Int],
        luminance: [Int],
        shadowClippedRatio: Double,
        highlightClippedRatio: Double,
        meanRed: Int = 0,
        meanGreen: Int = 0,
        meanBlue: Int = 0
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
        self.shadowClippedRatio = shadowClippedRatio
        self.highlightClippedRatio = highlightClippedRatio
        self.meanRed = meanRed
        self.meanGreen = meanGreen
        self.meanBlue = meanBlue
    }

    public static let empty = RGBHistogram(
        red: [Int](repeating: 0, count: 256),
        green: [Int](repeating: 0, count: 256),
        blue: [Int](repeating: 0, count: 256),
        luminance: [Int](repeating: 0, count: 256),
        shadowClippedRatio: 0,
        highlightClippedRatio: 0,
        meanRed: 0,
        meanGreen: 0,
        meanBlue: 0
    )
}

public enum HistogramCalculator {
    public static func compute(_ image: CIImage) -> RGBHistogram {
        let ext = image.extent
        guard ext.width > 0, ext.height > 0 else { return .empty }
        let scale = min(1.0, 128.0 / max(ext.width, ext.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rect = small.extent.integral
        let w = Int(rect.width), h = Int(rect.height)
        guard w > 0, h > 0 else { return .empty }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(small, toBitmap: &bytes, rowBytes: w * 4, bounds: rect, format: .RGBA8, colorSpace: cs)
        return buildBins(bytes: bytes, pixelCount: w * h)
    }

    private static func buildBins(bytes: [UInt8], pixelCount: Int) -> RGBHistogram {
        var r = [Int](repeating: 0, count: 256)
        var g = [Int](repeating: 0, count: 256)
        var b = [Int](repeating: 0, count: 256)
        var l = [Int](repeating: 0, count: 256)
        var shadClip = 0, highClip = 0
        var sumR = 0, sumG = 0, sumB = 0
        for i in 0..<pixelCount {
            let rv = Int(bytes[i * 4]), gv = Int(bytes[i * 4 + 1]), bv = Int(bytes[i * 4 + 2])
            let lv = min(max(Int((0.2126 * Double(rv) + 0.7152 * Double(gv) + 0.0722 * Double(bv)).rounded()), 0), 255)
            r[rv] += 1; g[gv] += 1; b[bv] += 1; l[lv] += 1
            sumR += rv; sumG += gv; sumB += bv
            if lv <= 2 { shadClip += 1 }
            if lv >= 253 { highClip += 1 }
        }
        let n = Double(max(pixelCount, 1))
        return RGBHistogram(
            red: r,
            green: g,
            blue: b,
            luminance: l,
            shadowClippedRatio: Double(shadClip) / n,
            highlightClippedRatio: Double(highClip) / n,
            meanRed: Int((Double(sumR) / n).rounded()),
            meanGreen: Int((Double(sumG) / n).rounded()),
            meanBlue: Int((Double(sumB) / n).rounded())
        )
    }
}
