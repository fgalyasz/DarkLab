import CoreImage
import DarkLabCore
import Foundation

public enum MaskCompositeStage {
    public static func apply(
        _ image: CIImage,
        masks: [LocalMask],
        resolvedMasks: [UUID: CIImage] = [:]
    ) -> CIImage {
        guard !masks.isEmpty else { return image }
        var out = image
        for mask in masks where mask.opacity > 0.001 {
            guard let maskImg = resolvedMasks[mask.id] ?? geometricMask(mask, extent: out.extent) else { continue }
            let adjusted = applyLocalAdjustments(out, mask: mask)
            let effectiveMask = mask.inverted ? invertMask(maskImg) : maskImg
            if let blend = CIFilter(name: "CIBlendWithMask") {
                blend.setValue(adjusted, forKey: kCIInputImageKey)
                blend.setValue(out, forKey: kCIInputBackgroundImageKey)
                blend.setValue(effectiveMask, forKey: kCIInputMaskImageKey)
                out = blend.outputImage ?? out
            }
        }
        return out
    }

    private static func applyLocalAdjustments(_ image: CIImage, mask: LocalMask) -> CIImage {
        var out = image
        if abs(mask.exposure) > 0.001, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(mask.exposure * mask.opacity, forKey: kCIInputEVKey)
            out = f.outputImage ?? out
        }
        if abs(mask.contrast) > 0.001 || abs(mask.saturation) > 0.001, let f = CIFilter(name: "CIColorControls") {
            let srgb = out.applyingFilter("CILinearToSRGBToneCurve")
            f.setValue(srgb, forKey: kCIInputImageKey)
            f.setValue(1.0 + mask.contrast * 0.4 * mask.opacity, forKey: kCIInputContrastKey)
            f.setValue(max(1.0 + mask.saturation * mask.opacity, 0), forKey: kCIInputSaturationKey)
            out = (f.outputImage ?? srgb).applyingFilter("CISRGBToneCurveToLinear")
        }
        return out
    }

    private static func geometricMask(_ mask: LocalMask, extent: CGRect) -> CIImage? {
        guard mask.kind == .radialGradient || mask.kind == .linearGradient else { return nil }
        let cx = extent.minX + mask.centerX * extent.width
        let cy = extent.minY + (1.0 - mask.centerY) * extent.height
        let r = max(mask.radiusX * min(extent.width, extent.height), 4)
        guard let f = CIFilter(name: "CIRadialGradient") else { return nil }
        f.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        f.setValue(r * 0.4, forKey: "inputRadius0")
        f.setValue(r, forKey: "inputRadius1")
        f.setValue(CIColor.white, forKey: "inputColor0")
        f.setValue(CIColor.clear, forKey: "inputColor1")
        return f.outputImage?.cropped(to: extent)
    }

    private static func invertMask(_ mask: CIImage) -> CIImage {
        CIFilter(name: "CIColorInvert", parameters: [kCIInputImageKey: mask])?.outputImage ?? mask
    }
}
