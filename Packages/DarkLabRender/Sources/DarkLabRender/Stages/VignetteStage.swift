import CoreImage
import DarkLabCore

public enum VignetteStage {
    public static func apply(_ image: CIImage, vignette: VignetteSettings) -> CIImage {
        guard abs(vignette.amount) > 0.001, let f = CIFilter(name: "CIVignette") else { return image }
        f.setValue(image, forKey: kCIInputImageKey)
        f.setValue(vignette.amount * 1.4, forKey: kCIInputIntensityKey)
        f.setValue(0.6 + vignette.feather * 1.4, forKey: kCIInputRadiusKey)
        return f.outputImage ?? image
    }
}
