import CoreImage
import DarkLabCore
import Foundation

public enum ColorGradingStage {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedKey: ColorGradingSettings?
    private nonisolated(unsafe) static var cachedData: Data?

    public static func apply(_ image: CIImage, grading: ColorGradingSettings) -> CIImage {
        let wheels = [grading.shadows, grading.midtones, grading.highlights, grading.global]
        let isNeutral = wheels.allSatisfy { abs($0.saturation) < 0.001 && abs($0.luminance) < 0.001 }
        guard !isNeutral else { return image }
        let cubeData = cachedCubeData(for: grading)
        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return image }
        filter.setValue(17, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage ?? image
    }

    private static func cachedCubeData(for grading: ColorGradingSettings) -> Data {
        cacheLock.lock()
        if cachedKey == grading, let existing = cachedData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildCubeData(grading: grading, size: 17)
        cacheLock.lock()
        cachedKey = grading
        cachedData = built
        cacheLock.unlock()
        return built
    }

    private static func buildCubeData(grading: ColorGradingSettings, size: Int) -> Data {
        var floats = [Float](repeating: 0, count: size * size * size * 4)
        let sTint = wheelTint(grading.shadows)
        let mTint = wheelTint(grading.midtones)
        let hTint = wheelTint(grading.highlights)
        let gTint = wheelTint(grading.global)
        let pivot = min(max(Float(0.5 + grading.balance * 0.25), 0.15), 0.85)
        let soft = max(Float(grading.blending), 0.1)
        var idx = 0
        for b in 0..<size {
            let fb = Float(b) / Float(size - 1)
            for g in 0..<size {
                let fg = Float(g) / Float(size - 1)
                for r in 0..<size {
                    let fr = Float(r) / Float(size - 1)
                    let lum = 0.2126 * fr + 0.7152 * fg + 0.0722 * fb
                    let wShad = 1.0 - smoothstep(0, pivot + soft * 0.4, lum)
                    let wHigh = smoothstep(pivot - soft * 0.4, 1.0, lum)
                    let wMid = max(0, 1.0 - wShad - wHigh)
                    floats[idx] = min(max(fr + sTint.0 * wShad + mTint.0 * wMid + hTint.0 * wHigh + gTint.0, 0), 1)
                    floats[idx + 1] = min(max(fg + sTint.1 * wShad + mTint.1 * wMid + hTint.1 * wHigh + gTint.1, 0), 1)
                    floats[idx + 2] = min(max(fb + sTint.2 * wShad + mTint.2 * wMid + hTint.2 * wHigh + gTint.2, 0), 1)
                    floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func wheelTint(_ w: ColorWheel) -> (Float, Float, Float) {
        let rad = Float(w.hue) * .pi / 180.0
        let sat = Float(w.saturation) * 0.35
        let lum = Float(w.luminance) * 0.25
        return (cos(rad) * sat + lum, cos(rad - 2.094395) * sat + lum, cos(rad + 2.094395) * sat + lum)
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / max(edge1 - edge0, 1e-5), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
