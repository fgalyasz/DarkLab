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
            f.setValue(min(max(1.0 + min(tone.highlights, 0) * 0.85, 0.1), 1.0), forKey: "inputHighlightAmount")
            f.setValue(min(max(tone.shadows * 0.72, -0.75), 0.90), forKey: "inputShadowAmount")
            out = f.outputImage ?? out
        }
        if abs(tone.contrast) > 0.001 || abs(tone.whites) > 0.001
            || abs(tone.blacks) > 0.001 || abs(tone.highlights) > 0.001 {
            out = applyPerceptualToneCurve(out, tone: tone)
        }
        return out
    }

    private static func applyPerceptualToneCurve(_ image: CIImage, tone: ToneSettings) -> CIImage {
        let srgb = image.applyingFilter("CILinearToSRGBToneCurve")
        guard let f = CIFilter(name: "CIToneCurve") else { return image }
        let c = tone.contrast
        let b = tone.blacks
        let w = tone.whites
        let hPos = max(tone.highlights, 0)
        let hNeg = min(tone.highlights, 0)
        let y0 = 0.0
        let y1 = clamp(0.25 - c * 0.12 + b * 0.14, 0.06, 0.45)
        let y2 = max(clamp(0.50 + hPos * 0.04 + (w + b) * 0.02, 0.30, 0.72), y1 + 0.06)
        let y3 = max(clamp(0.75 + c * 0.06 + w * 0.10 + hNeg * 0.08 + hPos * 0.14, 0.55, 0.92), y2 + 0.06)
        let y4 = max(clamp(1.0 + min(w, 0) * 0.08, 0.88, 1.0), min(y3 + 0.04, 1.0))
        f.setValue(srgb, forKey: kCIInputImageKey)
        f.setValue(CIVector(x: 0.0, y: y0), forKey: "inputPoint0")
        f.setValue(CIVector(x: 0.25, y: y1), forKey: "inputPoint1")
        f.setValue(CIVector(x: 0.50, y: y2), forKey: "inputPoint2")
        f.setValue(CIVector(x: 0.75, y: y3), forKey: "inputPoint3")
        f.setValue(CIVector(x: 1.0, y: y4), forKey: "inputPoint4")
        return (f.outputImage ?? srgb).applyingFilter("CISRGBToneCurveToLinear")
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
