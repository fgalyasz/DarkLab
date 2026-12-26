import CoreImage
import DarkLabCore
import Foundation

public enum PortraitDepthExtractor {
    public static func extractDisparity(from url: URL) -> CIImage? {
        if let disp = CIImage(contentsOf: url, options: [.auxiliaryDisparity: true]) {
            return disp
        }
        return CIImage(contentsOf: url, options: [.auxiliaryDepth: true])
    }
}

public enum PortraitDepthStage {
    public static func apply(
        _ image: CIImage,
        depthDisparity: CIImage?,
        settings: PortraitDepthSettings
    ) -> CIImage {
        guard settings.isEnabled else { return image }
        let clampedF = Float(min(max(settings.aperture, 1.4), 16.0))
        if let disparity = depthDisparity,
           let depthBlur = CIFilter(name: "CIDepthBlurEffect", parameters: [
               kCIInputImageKey: image,
               kCIInputDisparityImageKey: disparity,
               "inputAperture": clampedF
           ])?.outputImage {
            return depthBlur.cropped(to: image.extent)
        }
        return syntheticRadialBlur(image, settings: settings, aperture: Double(clampedF))
    }

    private static func syntheticRadialBlur(
        _ image: CIImage,
        settings: PortraitDepthSettings,
        aperture: Double
    ) -> CIImage {
        let ext = image.extent
        let radius = max(1.0, (16.0 - aperture) * 0.9)
        guard radius > 0.5,
              let radial = CIFilter(name: "CIRadialGradient") else { return image }
        let cx = ext.minX + settings.focusPointX * ext.width
        let cy = ext.minY + (1.0 - settings.focusPointY) * ext.height
        let minDim = min(ext.width, ext.height)
        radial.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        radial.setValue(minDim * 0.18, forKey: "inputRadius0")
        radial.setValue(minDim * 0.55, forKey: "inputRadius1")
        radial.setValue(CIColor.black, forKey: "inputColor0")
        radial.setValue(CIColor.white, forKey: "inputColor1")
        guard let mask = radial.outputImage?.cropped(to: ext),
              let varBlur = CIFilter(name: "CIMaskedVariableBlur") else { return image }
        varBlur.setValue(image.clampedToExtent(), forKey: kCIInputImageKey)
        varBlur.setValue(mask, forKey: "inputMask")
        varBlur.setValue(radius, forKey: kCIInputRadiusKey)
        return (varBlur.outputImage ?? image).cropped(to: ext)
    }
}
