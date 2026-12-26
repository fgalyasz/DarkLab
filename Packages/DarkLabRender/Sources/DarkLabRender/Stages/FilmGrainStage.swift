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
        let grainScale = 1.0 + settings.size * 3.5
        let scaled = noise
            .transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))
            .transformed(by: CGAffineTransform(scaleX: grainScale, y: grainScale))
            .cropped(to: ext)
        let opaqueGrain = forceOpaqueAndContrast(scaled, settings: settings)
        return blendGrain(image, grain: opaqueGrain, settings: settings)
    }

    private static func forceOpaqueAndContrast(_ noise: CIImage, settings: FilmGrainSettings) -> CIImage {
        var out = noise
        if let matrix = CIFilter(name: "CIColorMatrix") {
            matrix.setValue(out, forKey: kCIInputImageKey)
            matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputAVector")
            matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputBiasVector")
            out = matrix.outputImage ?? out
        }
        if let controls = CIFilter(name: "CIColorControls") {
            controls.setValue(out, forKey: kCIInputImageKey)
            controls.setValue(min(max(settings.chromaticity, 0), 1), forKey: kCIInputSaturationKey)
            controls.setValue(1.8 + settings.roughness * 1.8, forKey: kCIInputContrastKey)
            out = controls.outputImage ?? out
        }
        if let clamp = CIFilter(name: "CIColorClamp") {
            clamp.setValue(out, forKey: kCIInputImageKey)
            clamp.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputMinComponents")
            clamp.setValue(CIVector(x: 1, y: 1, z: 1, w: 1), forKey: "inputMaxComponents")
            out = clamp.outputImage ?? out
        }
        return out
    }

    private static func blendGrain(_ base: CIImage, grain: CIImage, settings: FilmGrainSettings) -> CIImage {
        let srgb = base.applyingFilter("CILinearToSRGBToneCurve")
        guard let softLight = CIFilter(name: "CISoftLightBlendMode") else { return base }
        softLight.setValue(grain, forKey: kCIInputImageKey)
        softLight.setValue(srgb, forKey: kCIInputBackgroundImageKey)
        guard let blended = softLight.outputImage?.cropped(to: base.extent) else { return base }
        let strength = min(max(settings.amount * (0.75 + settings.roughness * 0.22), 0), 0.97)
        let mask = buildBlendMask(srgb: srgb, strength: strength, settings: settings, extent: base.extent)
        guard let blend = CIFilter(name: "CIBlendWithMask") else { return base }
        blend.setValue(blended, forKey: kCIInputImageKey)
        blend.setValue(srgb, forKey: kCIInputBackgroundImageKey)
        blend.setValue(mask, forKey: kCIInputMaskImageKey)
        let finalSRGB = blend.outputImage?.cropped(to: base.extent) ?? srgb
        return finalSRGB.applyingFilter("CISRGBToneCurveToLinear")
    }

    private static func buildBlendMask(srgb: CIImage, strength: Double, settings: FilmGrainSettings, extent: CGRect) -> CIImage {
        let key = [settings.shadowWeight, settings.midtoneWeight, settings.highlightWeight, strength]
        guard let cube = CIFilter(name: "CIColorCubeWithColorSpace") else {
            return CIImage(color: CIColor(red: strength, green: strength, blue: strength, alpha: 1)).cropped(to: extent)
        }
        cube.setValue(17, forKey: "inputCubeDimension")
        cube.setValue(cachedWeightCube(key), forKey: "inputCubeData")
        cube.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        cube.setValue(srgb, forKey: kCIInputImageKey)
        return cube.outputImage?.cropped(to: extent)
            ?? CIImage(color: CIColor(red: strength, green: strength, blue: strength, alpha: 1)).cropped(to: extent)
    }

    private static func cachedWeightCube(_ key: [Double]) -> Data {
        cacheLock.lock()
        if cachedWeightsKey == key, let existing = cachedWeightsData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildWeightCube(s: Float(key[0]), m: Float(key[1]), h: Float(key[2]), strength: Float(key[3]), size: 17)
        cacheLock.lock()
        cachedWeightsKey = key
        cachedWeightsData = built
        cacheLock.unlock()
        return built
    }

    private static func buildWeightCube(s: Float, m: Float, h: Float, strength: Float, size: Int) -> Data {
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
                    let w = min(max((wShad * s + wMid * m + wHigh * h) * strength, 0), 1)
                    floats[idx] = w; floats[idx + 1] = w; floats[idx + 2] = w; floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
