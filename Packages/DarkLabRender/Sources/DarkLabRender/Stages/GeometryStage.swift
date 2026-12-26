import CoreImage
import DarkLabCore
import Foundation

public enum GeometryStage {
    public static func apply(_ image: CIImage, geometry: GeometrySettings) -> CIImage {
        apply(image, geometry: geometry, applyStraighten: true, applyCropAndTransform: true)
    }

    public static func apply(
        _ image: CIImage,
        geometry: GeometrySettings,
        applyStraighten: Bool,
        applyCropAndTransform: Bool
    ) -> CIImage {
        guard image.extent.width > 1, image.extent.height > 1 else { return image }
        var out = applyCropAndTransform ? applyOrientation(image, geometry: geometry) : image
        if applyCropAndTransform { out = applyPerspective(out, geometry: geometry) }
        if applyStraighten { out = applyStraightenRotation(out, angle: geometry.straightenAngle) }
        return applyCropAndTransform ? applyCrop(out, cropRect: geometry.cropRect) : out
    }

    private static func applyOrientation(_ image: CIImage, geometry: GeometrySettings) -> CIImage {
        var out = image
        let steps = ((geometry.rotation90 % 360) + 360) % 360 / 90
        for _ in 0..<steps {
            out = rotate90Clockwise(out)
        }
        if geometry.flipHorizontal {
            out = flip(out, horizontal: true)
        }
        if geometry.flipVertical {
            out = flip(out, horizontal: false)
        }
        return normalizeOrigin(out)
    }

    private static func rotate90Clockwise(_ image: CIImage) -> CIImage {
        let ext = image.extent
        let t = CGAffineTransform(translationX: ext.midX, y: ext.midY)
            .rotated(by: -.pi * 0.5)
            .translatedBy(x: -ext.midX, y: -ext.midY)
        return normalizeOrigin(image.transformed(by: t))
    }

    private static func flip(_ image: CIImage, horizontal: Bool) -> CIImage {
        let ext = image.extent
        let sx: CGFloat = horizontal ? -1 : 1
        let sy: CGFloat = horizontal ? 1 : -1
        let t = CGAffineTransform(translationX: ext.midX, y: ext.midY)
            .scaledBy(x: sx, y: sy)
            .translatedBy(x: -ext.midX, y: -ext.midY)
        return normalizeOrigin(image.transformed(by: t))
    }

    private static func applyPerspective(_ image: CIImage, geometry: GeometrySettings) -> CIImage {
        let vp = min(max(geometry.verticalPerspective, -1), 1)
        let hp = min(max(geometry.horizontalPerspective, -1), 1)
        guard abs(vp) > 0.001 || abs(hp) > 0.001 else { return image }
        let ext = image.extent
        let dx = ext.width * 0.16 * abs(vp)
        let dy = ext.height * 0.16 * abs(hp)
        let tl = CGPoint(x: ext.minX + (vp > 0 ? dx : 0), y: ext.maxY - (hp < 0 ? dy : 0))
        let tr = CGPoint(x: ext.maxX - (vp > 0 ? dx : 0), y: ext.maxY - (hp > 0 ? dy : 0))
        let bl = CGPoint(x: ext.minX + (vp < 0 ? dx : 0), y: ext.minY + (hp < 0 ? dy : 0))
        let br = CGPoint(x: ext.maxX - (vp < 0 ? dx : 0), y: ext.minY + (hp > 0 ? dy : 0))
        guard let f = CIFilter(name: "CIPerspectiveTransform") else { return image }
        f.setValue(image, forKey: kCIInputImageKey)
        f.setValue(CIVector(cgPoint: tl), forKey: "inputTopLeft")
        f.setValue(CIVector(cgPoint: tr), forKey: "inputTopRight")
        f.setValue(CIVector(cgPoint: bl), forKey: "inputBottomLeft")
        f.setValue(CIVector(cgPoint: br), forKey: "inputBottomRight")
        let insetX = max(tl.x, bl.x)
        let insetMaxX = min(tr.x, br.x)
        let insetY = max(bl.y, br.y)
        let insetMaxY = min(tl.y, tr.y)
        let safeRect = CGRect(x: insetX, y: insetY, width: max(insetMaxX - insetX, 2), height: max(insetMaxY - insetY, 2))
        return normalizeOrigin((f.outputImage ?? image).cropped(to: safeRect))
    }

    private static func applyStraightenRotation(_ image: CIImage, angle: Double) -> CIImage {
        guard abs(angle) > 0.01 else { return image }
        let ext = image.extent
        let rad = -angle * .pi / 180.0
        let scale = StraightenMath.inscribedScale(angleDegrees: angle, aspect: ext.width / max(ext.height, 1))
        let t = CGAffineTransform(translationX: ext.midX, y: ext.midY)
            .scaledBy(x: scale, y: scale)
            .rotated(by: rad)
            .translatedBy(x: -ext.midX, y: -ext.midY)
        return normalizeOrigin(image.transformed(by: t).cropped(to: ext))
    }

    private static func applyCrop(_ image: CIImage, cropRect: CropRect) -> CIImage {
        guard cropRect != .full else { return image }
        let ext = image.extent
        let rect = CGRect(
            x: ext.minX + cropRect.x * ext.width,
            y: ext.minY + (1.0 - cropRect.y - cropRect.height) * ext.height,
            width: max(cropRect.width * ext.width, 1),
            height: max(cropRect.height * ext.height, 1)
        )
        return normalizeOrigin(image.cropped(to: rect))
    }

    private static func normalizeOrigin(_ image: CIImage) -> CIImage {
        let ext = image.extent
        guard abs(ext.minX) > 0.01 || abs(ext.minY) > 0.01 else { return image }
        return image.transformed(by: CGAffineTransform(translationX: -ext.minX, y: -ext.minY))
    }
}
