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
    public static let standardZoomSteps: [Double] = [
        0.0625, 0.125, 0.25, 1.0 / 3.0, 0.5, 2.0 / 3.0, 1.0, 1.5, 2.0, 3.0, 4.0, 8.0
    ]

    public static func pixelDrawableSize(viewSize: CGSize, backingScale: Double) -> CGSize {
        guard viewSize.width > 0, viewSize.height > 0 else { return .zero }
        let s = max(backingScale, 1.0)
        return CGSize(
            width: max(1, (viewSize.width * s).rounded()),
            height: max(1, (viewSize.height * s).rounded())
        )
    }

    public static func logicalPixelSize(
        renderedSize: CGSize,
        previewSourceSize: CGSize?,
        originalSourceSize: CGSize?
    ) -> CGSize {
        guard renderedSize.width > 0, renderedSize.height > 0 else { return .zero }
        guard let prev = previewSourceSize, let orig = originalSourceSize,
              prev.width > 0, prev.height > 0, orig.width > 0, orig.height > 0 else { return renderedSize }
        let prevMax = max(prev.width, prev.height)
        let origMax = max(orig.width, orig.height)
        guard origMax > prevMax else { return renderedSize }
        let ratio = origMax / prevMax
        return CGSize(width: (renderedSize.width * ratio).rounded(), height: (renderedSize.height * ratio).rounded())
    }

    public static func fitZoomScale(
        imageSize: CGSize,
        viewSize: CGSize,
        backingScale: Double = 1.0
    ) -> Double {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else { return 0 }
        let s = max(backingScale, 1.0)
        return min((viewSize.width * s) / imageSize.width, (viewSize.height * s) / imageSize.height) * 0.94
    }

    public static func displayedImageRect(
        imageSize: CGSize,
        viewSize: CGSize,
        isFitToWindow: Bool,
        zoomScale: Double,
        panOffset: CGSize,
        backingScale: Double = 1.0
    ) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else { return .zero }
        let s = max(backingScale, 1.0)
        let scale = isFitToWindow ? fitZoomScale(imageSize: imageSize, viewSize: viewSize, backingScale: s) : zoomScale
        let w = (imageSize.width * scale) / s
        let h = (imageSize.height * scale) / s
        let x = (viewSize.width - w) * 0.5 + (isFitToWindow ? 0 : panOffset.width)
        let y = (viewSize.height - h) * 0.5 + (isFitToWindow ? 0 : panOffset.height)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    public static func renderTransform(
        imageExtent: CGRect,
        logicalPixelSize: CGSize? = nil,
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
        let pxPerPtX = drawableSize.width / effectiveView.width
        let pxPerPtY = drawableSize.height / effectiveView.height
        let targetSize = (logicalPixelSize.flatMap { $0.width > 0 && $0.height > 0 ? $0 : nil }) ?? imageExtent.size
        let rect = displayedImageRect(
            imageSize: targetSize,
            viewSize: effectiveView,
            isFitToWindow: isFitToWindow,
            zoomScale: zoomScale,
            panOffset: panOffset,
            backingScale: max(pxPerPtX, 1.0)
        )
        let sx = (rect.width * pxPerPtX) / imageExtent.width
        let sy = (rect.height * pxPerPtY) / imageExtent.height
        let ciX = rect.minX * pxPerPtX
        let ciY = (effectiveView.height - rect.maxY) * pxPerPtY
        return CGAffineTransform(translationX: ciX - imageExtent.minX * sx, y: ciY - imageExtent.minY * sy)
            .scaledBy(x: sx, y: sy)
    }

    public static func clampZoom(_ scale: Double) -> Double {
        min(max(scale, 0.0625), 8.0)
    }

    public static func nextZoomStep(after scale: Double) -> Double {
        standardZoomSteps.first { $0 > scale * 1.02 } ?? 8.0
    }

    public static func previousZoomStep(before scale: Double) -> Double {
        standardZoomSteps.last { $0 < scale / 1.02 } ?? 0.0625
    }

    public static func clampPan(
        offset: CGSize,
        imageSize: CGSize,
        viewSize: CGSize,
        scale: Double,
        backingScale: Double = 1.0
    ) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else { return .zero }
        let s = max(backingScale, 1.0)
        let maxX = max(0, (imageSize.width * scale / s - viewSize.width) * 0.5)
        let maxY = max(0, (imageSize.height * scale / s - viewSize.height) * 0.5)
        return CGSize(width: min(max(offset.width, -maxX), maxX), height: min(max(offset.height, -maxY), maxY))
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
