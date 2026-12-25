import CoreImage
import DarkLabCore

public enum BasicToneStage {
    public static func apply(_ image: CIImage, tone: ToneSettings) -> CIImage {
        var out = image
        if abs(tone.exposure) > 0.001, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(tone.exposure, forKey: kCIInputEVKey)
            out = f.outputImage ?? out
        }
        if abs(tone.highlights) > 0.001 || abs(tone.shadows) > 0.001,
           let f = CIFilter(name: "CIHighlightShadowAdjust") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(1.0 + tone.highlights * 0.5, forKey: "inputHighlightAmount")
            f.setValue(tone.shadows * 0.8, forKey: "inputShadowAmount")
            out = f.outputImage ?? out
        }
        if abs(tone.contrast) > 0.001 || abs(tone.whites) > 0.001 || abs(tone.blacks) > 0.001,
           let f = CIFilter(name: "CIColorControls") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(1.0 + tone.contrast * 0.45, forKey: kCIInputContrastKey)
            f.setValue((tone.whites + tone.blacks) * 0.08, forKey: kCIInputBrightnessKey)
            out = f.outputImage ?? out
        }
        return out
    }
}
