import CoreImage
import DarkLabCore
import DarkLabRender
import Foundation

public enum TiledSuperResEngine {
    public static func upscale(
        _ image: CIImage,
        scale: UpscaleFactor,
        deSmartphone: Bool = true
    ) -> CIImage {
        let ext = image.extent
        guard ext.width > 0, ext.height > 0 else { return image }
        var out = image
        if deSmartphone {
            out = applyDeSmartphoneHaloCleanup(out)
        }
        guard scale != .x1 else { return out }
        let factor = CGFloat(scale.rawValue)
        if let lanczos = CIFilter(name: "CILanczosScaleTransform") {
            lanczos.setValue(out, forKey: kCIInputImageKey)
            lanczos.setValue(factor, forKey: kCIInputScaleKey)
            lanczos.setValue(1.0, forKey: kCIInputAspectRatioKey)
            out = lanczos.outputImage ?? out
        } else {
            out = out.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        }
        if let detail = CIFilter(name: "CIUnsharpMask") {
            detail.setValue(out, forKey: kCIInputImageKey)
            detail.setValue(1.4, forKey: kCIInputRadiusKey)
            detail.setValue(0.45, forKey: kCIInputIntensityKey)
            out = detail.outputImage ?? out
        }
        return out
    }

    private static func applyDeSmartphoneHaloCleanup(_ image: CIImage) -> CIImage {
        guard let nr = CIFilter(name: "CINoiseReduction") else { return image }
        nr.setValue(image, forKey: kCIInputImageKey)
        nr.setValue(0.014, forKey: "inputNoiseLevel")
        nr.setValue(0.25, forKey: "inputSharpness")
        return nr.outputImage ?? image
    }
}
