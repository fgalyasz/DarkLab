import CoreImage
import DarkLabCore
import Foundation

public enum GeometryStage {
    public static func apply(_ image: CIImage, geometry: GeometrySettings) -> CIImage {
        var out = image
        let ext = image.extent
        guard ext.width > 1, ext.height > 1 else { return image }
        if abs(geometry.straightenAngle) > 0.01 {
            let rad = -geometry.straightenAngle * .pi / 180.0
            let cx = ext.midX
            let cy = ext.midY
            let t = CGAffineTransform(translationX: cx, y: cy)
                .rotated(by: rad)
                .translatedBy(x: -cx, y: -cy)
            out = out.transformed(by: t)
        }
        let c = geometry.cropRect
        if c != .full {
            let rect = CGRect(
                x: ext.minX + c.x * ext.width,
                y: ext.minY + (1.0 - c.y - c.height) * ext.height,
                width: max(c.width * ext.width, 1),
                height: max(c.height * ext.height, 1)
            )
            out = out.cropped(to: rect)
            out = out.transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        }
        return out
    }
}
