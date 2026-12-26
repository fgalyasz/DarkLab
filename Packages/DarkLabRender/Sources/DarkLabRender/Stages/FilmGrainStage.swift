import CoreImage
import DarkLabCore
import Foundation

public enum FilmGrainStage {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedWeightsKey: [Double]?
    private nonisolated(unsafe) static var cachedWeightsData: Data?

    public static func apply(_ image: CIImage, settings: FilmGrainSettings) -> CIImage {
        guard settings.amount > 0.001 else { return image }
        let ext = image.extent
        guard ext.width > 0, ext.height > 0,
              let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        let offsetX = CGFloat(settings.seed % 997) * 13.0
        let offsetY = CGFloat((settings.seed / 997) % 997) * 17.0
        let grainScale = 1.0 + settings.size * 1.6
        let scaled = noise
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
            .transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
            .cropped(to: ext)
        let monochrome = mixChroma(scaled, chromaticity: settings.chromaticity)
        let weighted = applyGrainAmount(monochrome, amount: settings.amount, roughness: settings.roughness)
        let zoneMasked = applyLuminanceWeights(grain: weighted, base: image, settings: settings)
        return blendGrain(image, grain: zoneMasked)
    }

    private static func mixChroma(_ noise: CIImage, chromaticity: Double) -> CIImage {
        guard let sat = CIFilter(name: "CIColorControls") else { return noise }
        sat.setValue(noise, forKey: kCIInputImageKey)
        sat.setValue(min(max(chromaticity, 0), 1), forKey: kCIInputSaturationKey)
        return sat.outputImage ?? noise
    }

    private static func applyGrainAmount(_ noise: CIImage, amount: Double, roughness: Double) -> CIImage {
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return noise }
        let alpha = CGFloat(min(max(amount * (0.14 + roughness * 0.08), 0), 0.45))
        matrix.setValue(noise, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
        return matrix.outputImage ?? noise
    }

    private static func applyLuminanceWeights(grain: CIImage, base: CIImage, settings: FilmGrainSettings) -> CIImage {
        let key = [settings.shadowWeight, settings.midtoneWeight, settings.highlightWeight]
        guard key.contains(where: { abs($0 - 1.0) > 0.01 }),
              let cube = CIFilter(name: "CIColorCubeWithColorSpace") else { return grain }
        cube.setValue(17, forKey: "inputCubeDimension")
        cube.setValue(cachedWeightCube(key), forKey: "inputCubeData")
        cube.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        cube.setValue(base, forKey: kCIInputImageKey)
        guard let mask = cube.outputImage,
              let clear = CIFilter(name: "CIColorMatrix", parameters: [
                kCIInputImageKey: grain,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0)
              ])?.outputImage,
              let blend = CIFilter(name: "CIBlendWithMask") else { return grain }
        blend.setValue(grain, forKey: kCIInputImageKey)
        blend.setValue(clear, forKey: kCIInputBackgroundImageKey)
        blend.setValue(mask, forKey: kCIInputMaskImageKey)
        return blend.outputImage ?? grain
    }

    private static func cachedWeightCube(_ weights: [Double]) -> Data {
        cacheLock.lock()
        if cachedWeightsKey == weights, let existing = cachedWeightsData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildWeightCube(s: Float(weights[0]), m: Float(weights[1]), h: Float(weights[2]), size: 17)
        cacheLock.lock()
        cachedWeightsKey = weights
        cachedWeightsData = built
        cacheLock.unlock()
        return built
    }

    private static func buildWeightCube(s: Float, m: Float, h: Float, size: Int) -> Data {
        var floats = [Float](repeating: 0, count: size * size * size * 4)
        var idx = 0
        for b in 0..<size {
            let fb = Float(b) / Float(size - 1)
            for g in 0..<size {
                let fg = Float(g) / Float(size - 1)
                for r in 0..<size {
                    let fr = Float(r) / Float(size - 1)
                    let lum = 0.2126 * fr + 0.7152 * fg + 0.0722 * fb
                    let wShad = max(0, 1.0 - lum * 2.5)
                    let wHigh = max(0, (lum - 0.6) * 2.5)
                    let wMid = max(0, 1.0 - wShad - wHigh)
                    let w = min(max(wShad * s + wMid * m + wHigh * h, 0), 1)
                    floats[idx] = w; floats[idx + 1] = w; floats[idx + 2] = w; floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func blendGrain(_ base: CIImage, grain: CIImage) -> CIImage {
        let srgb = base.applyingFilter("CILinearToSRGBToneCurve")
        guard let softLight = CIFilter(name: "CISoftLightBlendMode") else { return base }
        softLight.setValue(grain, forKey: kCIInputImageKey)
        softLight.setValue(srgb, forKey: kCIInputBackgroundImageKey)
        let blended = softLight.outputImage?.cropped(to: base.extent) ?? srgb
        return blended.applyingFilter("CISRGBToneCurveToLinear")
    }
}
