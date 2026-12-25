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
            f.setValue(min(max(1.0 + min(tone.highlights, 0) * 0.9, 0.05), 1.0), forKey: "inputHighlightAmount")
            f.setValue(min(max(tone.shadows * 0.85, -1.0), 1.0), forKey: "inputShadowAmount")
            out = f.outputImage ?? out
        }
        if tone.highlights > 0.001, let f = CIFilter(name: "CIToneCurve") {
            f.setValue(out, forKey: kCIInputImageKey)
            f.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
            f.setValue(CIVector(x: 0.25, y: 0.25), forKey: "inputPoint1")
            f.setValue(CIVector(x: 0.50, y: 0.50 + tone.highlights * 0.06), forKey: "inputPoint2")
            f.setValue(CIVector(x: 0.75, y: min(0.75 + tone.highlights * 0.16, 0.98)), forKey: "inputPoint3")
            f.setValue(CIVector(x: 1.0, y: 1.0), forKey: "inputPoint4")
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
