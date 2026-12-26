import CoreImage
import DarkLabCore
import Foundation

public enum ToneCurveStage {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedKey: ToneCurveSettings?
    private nonisolated(unsafe) static var cachedData: Data?

    public static func apply(_ image: CIImage, curve: ToneCurveSettings) -> CIImage {
        let hasParametric = abs(curve.shadowsLift) > 0.001 || abs(curve.darks) > 0.001
            || abs(curve.lights) > 0.001 || abs(curve.highlightsLift) > 0.001
        let hasSpline = curve.rgbPoints != ToneCurveSettings.linearPoints
            || curve.redPoints != ToneCurveSettings.linearPoints
            || curve.greenPoints != ToneCurveSettings.linearPoints
            || curve.bluePoints != ToneCurveSettings.linearPoints
        guard hasParametric || hasSpline else { return image }
        let cubeData = cachedCubeData(for: curve)
        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return image }
        filter.setValue(17, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage ?? image
    }

    private static func cachedCubeData(for curve: ToneCurveSettings) -> Data {
        cacheLock.lock()
        if cachedKey == curve, let existing = cachedData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildCubeData(curve: curve, size: 17)
        cacheLock.lock()
        cachedKey = curve
        cachedData = built
        cacheLock.unlock()
        return built
    }

    private static func buildCubeData(curve: ToneCurveSettings, size: Int) -> Data {
        let rgbLUT = combinedMasterLUT(curve: curve)
        let rLUT = SplineCurveEvaluator.evaluateLUT(points: curve.redPoints, samples: 256)
        let gLUT = SplineCurveEvaluator.evaluateLUT(points: curve.greenPoints, samples: 256)
        let bLUT = SplineCurveEvaluator.evaluateLUT(points: curve.bluePoints, samples: 256)
        var floats = [Float](repeating: 0, count: size * size * size * 4)
        var idx = 0
        for b in 0..<size {
            let fb = sampleLUT(bLUT, val: sampleLUT(rgbLUT, val: Double(b) / Double(size - 1)))
            for g in 0..<size {
                let fg = sampleLUT(gLUT, val: sampleLUT(rgbLUT, val: Double(g) / Double(size - 1)))
                for r in 0..<size {
                    let fr = sampleLUT(rLUT, val: sampleLUT(rgbLUT, val: Double(r) / Double(size - 1)))
                    floats[idx] = Float(fr)
                    floats[idx + 1] = Float(fg)
                    floats[idx + 2] = Float(fb)
                    floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func combinedMasterLUT(curve: ToneCurveSettings) -> [Double] {
        let splineLUT = SplineCurveEvaluator.evaluateLUT(points: curve.rgbPoints, samples: 256)
        let paramPts = [
            CurvePoint(x: 0.0, y: clamp(curve.shadowsLift * 0.35, 0, 0.35)),
            CurvePoint(x: 0.25, y: clamp(0.25 + curve.darks * 0.18 + curve.shadowsLift * 0.2, 0.02, 0.6)),
            CurvePoint(x: 0.50, y: clamp(0.50 + (curve.lights + curve.darks) * 0.1, 0.15, 0.85)),
            CurvePoint(x: 0.75, y: clamp(0.75 + curve.lights * 0.18, 0.4, 0.98)),
            CurvePoint(x: 1.0, y: clamp(1.0 + curve.highlightsLift * 0.35, 0.65, 1.0))
        ]
        let paramLUT = SplineCurveEvaluator.evaluateLUT(points: paramPts, samples: 256)
        return (0..<256).map { idx in
            sampleLUT(splineLUT, val: paramLUT[idx])
        }
    }

    private static func sampleLUT(_ lut: [Double], val: Double) -> Double {
        let clamped = clamp(val, 0, 1) * Double(lut.count - 1)
        let lo = Int(clamped)
        let hi = min(lo + 1, lut.count - 1)
        let frac = clamped - Double(lo)
        return lut[lo] * (1.0 - frac) + lut[hi] * frac
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
