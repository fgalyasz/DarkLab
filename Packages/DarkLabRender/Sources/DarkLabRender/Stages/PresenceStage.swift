import CoreImage
import DarkLabCore

public enum PresenceStage {
    public static func apply(_ image: CIImage, presence: PresenceSettings) -> CIImage {
        var out = image
        if abs(presence.clarity) > 0.001 || abs(presence.texture) > 0.001,
           let f = CIFilter(name: "CIUnsharpMask") {
            let amount = (presence.clarity * 0.5 + presence.texture * 0.4)
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(abs(presence.clarity) > abs(presence.texture) ? 18.0 : 2.5, forKey: kCIInputRadiusKey)
            f.setValue(max(amount, -0.5), forKey: kCIInputIntensityKey)
            out = f.outputImage ?? out
        }
        if abs(presence.dehaze) > 0.001, let f = CIFilter(name: "CIColorControls") {
            let srgb = out.applyingFilter("CILinearToSRGBToneCurve")
            f.setValue(srgb, forKey: kCIInputImageKey)
            f.setValue(max(1.0 + presence.dehaze * 0.18, 0.2), forKey: kCIInputContrastKey)
            f.setValue(max(1.0 + presence.dehaze * 0.16, 0.0), forKey: kCIInputSaturationKey)
            f.setValue(-presence.dehaze * 0.015, forKey: kCIInputBrightnessKey)
            out = (f.outputImage ?? srgb).applyingFilter("CISRGBToneCurveToLinear")
        }
        if abs(presence.vibrance) > 0.001, let f = CIFilter(name: "CIVibrance") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(presence.vibrance, forKey: "inputAmount")
            out = f.outputImage ?? out
        }
        if abs(presence.saturation) > 0.001, let f = CIFilter(name: "CIColorControls") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(max(1.0 + presence.saturation, 0), forKey: kCIInputSaturationKey)
            out = f.outputImage ?? out
        }
        return out
    }
}
