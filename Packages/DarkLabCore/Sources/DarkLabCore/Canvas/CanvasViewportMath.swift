import CoreGraphics
import Foundation

public enum CropHandle: CaseIterable, Sendable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case top
    case bottom
    case left
    case right
    case move
}

public enum CanvasViewportMath {
    public static func pixelDrawableSize(viewSize: CGSize, backingScale: Double) -> CGSize {
        guard viewSize.width > 0, viewSize.height > 0 else { return .zero }
        let s = max(backingScale, 1.0)
        return CGSize(
            width: max(1, (viewSize.width * s).rounded()),
            height: max(1, (viewSize.height * s).rounded())
        )
    }

    public static func displayedImageRect(
        imageSize: CGSize,
        viewSize: CGSize,
        isFitToWindow: Bool,
        zoomScale: Double,
        panOffset: CGSize
    ) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else {
            return .zero
        }
        let scale = isFitToWindow
            ? min(viewSize.width / imageSize.width, viewSize.height / imageSize.height) * 0.94
            : zoomScale
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        let x = (viewSize.width - w) * 0.5 + (isFitToWindow ? 0 : panOffset.width)
        let y = (viewSize.height - h) * 0.5 + (isFitToWindow ? 0 : panOffset.height)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    public static func renderTransform(
        imageExtent: CGRect,
        drawableSize: CGSize,
        viewSize: CGSize,
        isFitToWindow: Bool,
        zoomScale: Double,
        panOffset: CGSize
    ) -> CGAffineTransform {
        guard imageExtent.width > 0, imageExtent.height > 0, drawableSize.width > 0, drawableSize.height > 0 else {
            return .identity
        }
        let effectiveView = (viewSize.width > 0 && viewSize.height > 0) ? viewSize : drawableSize
        let rect = displayedImageRect(
            imageSize: imageExtent.size,
            viewSize: effectiveView,
            isFitToWindow: isFitToWindow,
            zoomScale: zoomScale,
            panOffset: panOffset
        )
        let pxPerPtX = drawableSize.width / effectiveView.width
        let pxPerPtY = drawableSize.height / effectiveView.height
        let sx = (rect.width * pxPerPtX) / imageExtent.width
        let sy = (rect.height * pxPerPtY) / imageExtent.height
        let ciX = rect.minX * pxPerPtX
        let ciY = (effectiveView.height - rect.maxY) * pxPerPtY
        return CGAffineTransform(translationX: ciX - imageExtent.minX * sx, y: ciY - imageExtent.minY * sy)
            .scaledBy(x: sx, y: sy)
    }

    public static func clampZoom(_ scale: Double) -> Double {
        min(max(scale, 0.25), 4.0)
    }

    public static func clampPan(
        offset: CGSize,
        imageSize: CGSize,
        viewSize: CGSize,
        scale: Double
    ) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else {
            return .zero
        }
        let maxX = max(0, (imageSize.width * scale - viewSize.width) * 0.5)
        let maxY = max(0, (imageSize.height * scale - viewSize.height) * 0.5)
        let cx = min(max(offset.width, -maxX), maxX)
        let cy = min(max(offset.height, -maxY), maxY)
        return CGSize(width: cx, height: cy)
    }

    public static func viewToNormalizedImage(point: CGPoint, imageRect: CGRect) -> CGPoint? {
        guard imageRect.width > 0, imageRect.height > 0, imageRect.contains(point) else { return nil }
        let nx = (point.x - imageRect.minX) / imageRect.width
        let ny = (point.y - imageRect.minY) / imageRect.height
        return CGPoint(x: min(max(nx, 0), 1), y: min(max(ny, 0), 1))
    }

    public static func resizedCrop(
        _ rect: CropRect,
        handle: CropHandle,
        deltaX: Double,
        deltaY: Double,
        lockedAspect: Double?,
        imageAspect: Double
    ) -> CropRect {
        if handle == .move { return moveCrop(rect, deltaX: deltaX, deltaY: deltaY) }
        var left = rect.x
        var top = rect.y
        var right = rect.x + rect.width
        var bottom = rect.y + rect.height
        applyHandleDelta(handle, dx: deltaX, dy: deltaY, left: &left, top: &top, right: &right, bottom: &bottom)
        clampBounds(left: &left, top: &top, right: &right, bottom: &bottom)
        if let aspect = lockedAspect, aspect > 0, imageAspect > 0 {
            enforceAspect(handle: handle, normAspect: aspect / imageAspect, left: &left, top: &top, right: &right, bottom: &bottom)
        }
        return CropRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func moveCrop(_ rect: CropRect, deltaX: Double, deltaY: Double) -> CropRect {
        let nx = min(max(rect.x + deltaX, 0), 1.0 - rect.width)
        let ny = min(max(rect.y + deltaY, 0), 1.0 - rect.height)
        return CropRect(x: nx, y: ny, width: rect.width, height: rect.height)
    }

    private static func applyHandleDelta(
        _ handle: CropHandle,
        dx: Double,
        dy: Double,
        left: inout Double,
        top: inout Double,
        right: inout Double,
        bottom: inout Double
    ) {
        if handle == .topLeft || handle == .bottomLeft || handle == .left { left += dx }
        if handle == .topRight || handle == .bottomRight || handle == .right { right += dx }
        if handle == .topLeft || handle == .topRight || handle == .top { top += dy }
        if handle == .bottomLeft || handle == .bottomRight || handle == .bottom { bottom += dy }
    }

    private static func clampBounds(
        left: inout Double,
        top: inout Double,
        right: inout Double,
        bottom: inout Double
    ) {
        let minSize = 0.05
        left = min(max(left, 0), right - minSize)
        top = min(max(top, 0), bottom - minSize)
        right = max(min(right, 1), left + minSize)
        bottom = max(min(bottom, 1), top + minSize)
    }

    private static func enforceAspect(
        handle: CropHandle,
        normAspect: Double,
        left: inout Double,
        top: inout Double,
        right: inout Double,
        bottom: inout Double
    ) {
        let w = right - left
        let h = bottom - top
        let targetH = w / normAspect
        if handle == .top || handle == .bottom {
            let targetW = min(h * normAspect, 1.0 - left)
            right = left + max(targetW, 0.05)
            bottom = top + max((right - left) / normAspect, 0.05)
            return
        }
        if top + targetH <= 1.0 {
            bottom = top + max(targetH, 0.05)
        } else {
            bottom = 1.0
            let fittedW = (bottom - top) * normAspect
            right = min(left + max(fittedW, 0.05), 1.0)
        }
    }
}
