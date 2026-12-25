import CoreImage
import DarkLabCore

public enum DetailStage {
    public static func apply(
        _ image: CIImage,
        detail: DetailSettings,
        interactivePreview: Bool = false
    ) -> CIImage {
        var out = image
        let runNR = !interactivePreview
            ? (detail.luminanceNR > 0.001 || detail.deSmartphoneHalo > 0.001)
            : (detail.luminanceNR > 0.15)
        if runNR, let nr = CIFilter(name: "CINoiseReduction") {
            nr.setValue(out, forKey: kCIInputImageKey)
            nr.setValue(detail.luminanceNR * 0.04 + detail.deSmartphoneHalo * 0.012, forKey: "inputNoiseLevel")
            nr.setValue(max(0.4 - detail.deSmartphoneHalo * 0.2, 0.05), forKey: "inputSharpness")
            out = nr.outputImage ?? out
        }
        if detail.sharpening > 0.001, let sharp = CIFilter(name: "CISharpenLuminance") {
            sharp.setValue(out, forKey: kCIInputImageKey)
            sharp.setValue(detail.sharpening * 0.8, forKey: kCIInputSharpnessKey)
            out = sharp.outputImage ?? out
        }
        return out
    }
}
