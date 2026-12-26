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
        if detail.colorNR > 0.001 {
            out = applyColorNR(out, amount: detail.colorNR)
        }
        if detail.sharpening > 0.001, let sharp = CIFilter(name: "CISharpenLuminance") {
            sharp.setValue(out, forKey: kCIInputImageKey)
            sharp.setValue(detail.sharpening * 0.8, forKey: kCIInputSharpnessKey)
            out = sharp.outputImage ?? out
        }
        return out
    }

    private static func applyColorNR(_ image: CIImage, amount: Double) -> CIImage {
        let radius = 1.5 + min(max(amount, 0), 1) * 6.0
        let blurred = image.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: image.extent)
        guard let colorBlend = CIFilter(name: "CIColorBlendMode") else { return image }
        colorBlend.setValue(blurred, forKey: kCIInputImageKey)
        colorBlend.setValue(image, forKey: kCIInputBackgroundImageKey)
        guard let chromaSmooth = colorBlend.outputImage else { return image }
        guard let alpha = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: chromaSmooth,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(min(max(amount, 0), 1)))
        ])?.outputImage else { return image }
        return alpha.composited(over: image).cropped(to: image.extent)
    }
}
