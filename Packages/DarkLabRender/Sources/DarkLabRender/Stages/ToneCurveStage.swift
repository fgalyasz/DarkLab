import CoreImage
import DarkLabCore

public enum ToneCurveStage {
    public static func apply(_ image: CIImage, curve: ToneCurveSettings) -> CIImage {
        let hasParametric = abs(curve.shadowsLift) > 0.001 || abs(curve.darks) > 0.001
            || abs(curve.lights) > 0.001 || abs(curve.highlightsLift) > 0.001
        let hasPoints = curve.rgbPoints != ToneCurveSettings.linearPoints
        guard hasParametric || hasPoints else { return image }
        guard let f = CIFilter(name: "CIToneCurve") else { return image }
        let srgb = image.applyingFilter("CILinearToSRGBToneCurve")
        f.setValue(srgb, forKey: kCIInputImageKey)
        let p0 = CGPoint(x: 0.0, y: clamp(curve.shadowsLift * 0.35, 0, 0.35))
        let p1 = CGPoint(x: 0.25, y: clamp(0.25 + curve.darks * 0.18 + curve.shadowsLift * 0.2, 0.02, 0.6))
        let p2 = CGPoint(x: 0.50, y: clamp(0.50 + (curve.lights + curve.darks) * 0.1, 0.15, 0.85))
        let p3 = CGPoint(x: 0.75, y: clamp(0.75 + curve.lights * 0.18, 0.4, 0.98))
        let p4 = CGPoint(x: 1.0, y: clamp(1.0 + curve.highlightsLift * 0.35, 0.65, 1.0))
        f.setValue(CIVector(cgPoint: p0), forKey: "inputPoint0")
        f.setValue(CIVector(cgPoint: p1), forKey: "inputPoint1")
        f.setValue(CIVector(cgPoint: p2), forKey: "inputPoint2")
        f.setValue(CIVector(cgPoint: p3), forKey: "inputPoint3")
        f.setValue(CIVector(cgPoint: p4), forKey: "inputPoint4")
        return (f.outputImage ?? srgb).applyingFilter("CISRGBToneCurveToLinear")
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
