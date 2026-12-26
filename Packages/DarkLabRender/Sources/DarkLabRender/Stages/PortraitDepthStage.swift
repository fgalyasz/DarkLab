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
        if let disparity = depthDisparity {
            let aligned = alignDisparity(disparity, to: image.extent)
            let focus = normalizedFocusRect(settings: settings)
            if let depthBlur = CIFilter(name: "CIDepthBlurEffect", parameters: [
                kCIInputImageKey: image,
                kCIInputDisparityImageKey: aligned,
                "inputAperture": clampedF,
                "inputFocusRect": focus
            ])?.outputImage {
                return depthBlur.cropped(to: image.extent)
            }
        }
        return syntheticRadialBlur(image, settings: settings, aperture: Double(clampedF))
    }

    private static func alignDisparity(_ disparity: CIImage, to extent: CGRect) -> CIImage {
        let de = disparity.extent
        guard de.width > 0, de.height > 0 else { return disparity }
        let sx = extent.width / de.width
        let sy = extent.height / de.height
        return disparity.transformed(by: CGAffineTransform(translationX: extent.minX - de.minX * sx, y: extent.minY - de.minY * sy)
            .scaledBy(x: sx, y: sy))
    }

    private static func normalizedFocusRect(settings: PortraitDepthSettings) -> CIVector {
        let fx = min(max(settings.focusPointX, 0.04), 0.96)
        let fy = min(max(1.0 - settings.focusPointY, 0.04), 0.96)
        return CIVector(x: fx - 0.04, y: fy - 0.04, z: 0.08, w: 0.08)
    }

    private static func syntheticRadialBlur(
        _ image: CIImage,
        settings: PortraitDepthSettings,
        aperture: Double
    ) -> CIImage {
        let ext = image.extent
        let radius = max(1.5, (16.0 - aperture) * 1.4)
        guard let radial = CIFilter(name: "CIRadialGradient") else { return image }
        let cx = ext.minX + min(max(settings.focusPointX, 0), 1) * ext.width
        let cy = ext.minY + (1.0 - min(max(settings.focusPointY, 0), 1)) * ext.height
        let minDim = min(ext.width, ext.height)
        radial.setValue(CIVector(x: cx, y: cy), forKey: "inputCenter")
        radial.setValue(minDim * 0.16, forKey: "inputRadius0")
        radial.setValue(minDim * 0.50, forKey: "inputRadius1")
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
