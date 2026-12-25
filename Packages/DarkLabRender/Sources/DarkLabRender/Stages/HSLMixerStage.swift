import CoreImage
import DarkLabCore
import Foundation

public enum HSLMixerStage {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedKey: HSLSettings?
    private nonisolated(unsafe) static var cachedData: Data?

    public static func apply(_ image: CIImage, hsl: HSLSettings) -> CIImage {
        let bands = [hsl.red, hsl.orange, hsl.yellow, hsl.green, hsl.aqua, hsl.blue, hsl.purple, hsl.magenta]
        let isNeutral = bands.allSatisfy { abs($0.hue) < 0.001 && abs($0.saturation) < 0.001 && abs($0.luminance) < 0.001 }
        guard !isNeutral else { return image }
        let cubeData = cachedCubeData(for: hsl, bands: bands)
        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return image }
        filter.setValue(17, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage ?? image
    }

    private static func cachedCubeData(for hsl: HSLSettings, bands: [HSLBand]) -> Data {
        cacheLock.lock()
        if cachedKey == hsl, let existing = cachedData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildCubeData(bands: bands, size: 17)
        cacheLock.lock()
        cachedKey = hsl
        cachedData = built
        cacheLock.unlock()
        return built
    }

    private static func buildCubeData(bands: [HSLBand], size: Int) -> Data {
        var floats = [Float](repeating: 0, count: size * size * size * 4)
        let centers: [Float] = [0.0, 0.083, 0.166, 0.333, 0.5, 0.666, 0.777, 0.888]
        var idx = 0
        for b in 0..<size {
            let fb = Float(b) / Float(size - 1)
            for g in 0..<size {
                let fg = Float(g) / Float(size - 1)
                for r in 0..<size {
                    let fr = Float(r) / Float(size - 1)
                    let out = transformRGB(fr, fg, fb, bands: bands, centers: centers)
                    floats[idx] = out.0; floats[idx + 1] = out.1; floats[idx + 2] = out.2; floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func transformRGB(_ r: Float, _ g: Float, _ b: Float, bands: [HSLBand], centers: [Float]) -> (Float, Float, Float) {
        var (h, s, l) = rgbToHsl(r, g, b)
        var dh: Float = 0, ds: Float = 0, dl: Float = 0
        for i in 0..<8 {
            var dist = abs(h - centers[i])
            dist = min(dist, 1.0 - dist)
            let w = max(Float(0), 1.0 - dist * 7.5)
            dh += Float(bands[i].hue) * w
            ds += Float(bands[i].saturation) * w
            dl += Float(bands[i].luminance) * w
        }
        h = (h + dh * 0.1).truncatingRemainder(dividingBy: 1.0)
        if h < 0 { h += 1.0 }
        s = min(max(s * (1.0 + ds), 0), 1)
        l = min(max(l + dl * 0.25 * s, 0), 1)
        return hslToRgb(h, s, l)
    }

    private static func rgbToHsl(_ r: Float, _ g: Float, _ b: Float) -> (Float, Float, Float) {
        let mx = max(r, max(g, b)), mn = min(r, min(g, b))
        let l = (mx + mn) * 0.5
        let d = mx - mn
        guard d > 1e-5 else { return (0, 0, l) }
        let s = l > 0.5 ? d / max(2.0 - mx - mn, 1e-5) : d / max(mx + mn, 1e-5)
        var h: Float = 0
        if mx == r { h = (g - b) / d + (g < b ? 6.0 : 0.0) }
        else if mx == g { h = (b - r) / d + 2.0 }
        else { h = (r - g) / d + 4.0 }
        return (h / 6.0, s, l)
    }

    private static func hslToRgb(_ h: Float, _ s: Float, _ l: Float) -> (Float, Float, Float) {
        guard s > 1e-5 else { return (l, l, l) }
        let q = l < 0.5 ? l * (1.0 + s) : l + s - l * s
        let p = 2.0 * l - q
        return (hueToRgb(p, q, h + 1.0 / 3.0), hueToRgb(p, q, h), hueToRgb(p, q, h - 1.0 / 3.0))
    }

    private static func hueToRgb(_ p: Float, _ q: Float, _ t: Float) -> Float {
        var tt = t.truncatingRemainder(dividingBy: 1.0)
        if tt < 0 { tt += 1.0 }
        if tt < 1.0 / 6.0 { return p + (q - p) * 6.0 * tt }
        if tt < 0.5 { return q }
        if tt < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - tt) * 6.0 }
        return p
    }
}
