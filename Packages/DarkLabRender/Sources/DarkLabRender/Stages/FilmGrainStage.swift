import CoreImage
import DarkLabCore
import Foundation

public enum FilmGrainStage {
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
        return blendGrain(image, grain: weighted)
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

    private static func blendGrain(_ base: CIImage, grain: CIImage) -> CIImage {
        let srgb = base.applyingFilter("CILinearToSRGBToneCurve")
        guard let softLight = CIFilter(name: "CISoftLightBlendMode") else { return base }
        softLight.setValue(grain, forKey: kCIInputImageKey)
        softLight.setValue(srgb, forKey: kCIInputBackgroundImageKey)
        let blended = softLight.outputImage?.cropped(to: base.extent) ?? srgb
        return blended.applyingFilter("CISRGBToneCurveToLinear")
    }
}
