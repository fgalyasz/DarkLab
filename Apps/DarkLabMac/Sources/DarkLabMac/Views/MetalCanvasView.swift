import AppKit
import CoreImage
import DarkLabCore
import DarkLabRender
import Metal
import MetalKit
import SwiftUI

public struct HistogramOverlayView: View {
    public let histogram: RGBHistogram

    public init(histogram: RGBHistogram) {
        self.histogram = histogram
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Canvas { ctx, size in
                drawChannel(ctx: ctx, size: size, bins: histogram.red, color: .red.opacity(0.65))
                drawChannel(ctx: ctx, size: size, bins: histogram.green, color: .green.opacity(0.65))
                drawChannel(ctx: ctx, size: size, bins: histogram.blue, color: .blue.opacity(0.65))
                drawChannel(ctx: ctx, size: size, bins: histogram.luminance, color: .white.opacity(0.45))
            }
            .frame(width: 176, height: 64)
            HStack(spacing: 10) {
                Text("S: \(Int(histogram.shadowClippedRatio * 100))%")
                Spacer()
                Text("H: \(Int(histogram.highlightClippedRatio * 100))%")
            }
            .frame(width: 176)
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.secondary)
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.12), lineWidth: 1))
    }

    private func drawChannel(ctx: GraphicsContext, size: CGSize, bins: [Int], color: Color) {
        let maxVal = max(bins.max() ?? 1, 1)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for (i, v) in bins.enumerated() {
            let x = CGFloat(i) / 255.0 * size.width
            let y = size.height - (CGFloat(v) / CGFloat(maxVal)) * size.height
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }
}

public struct MetalCanvasView: NSViewRepresentable {
    public let originalImage: CIImage?
    public let renderedImage: CIImage?
    public let renderRevision: Int
    public let showBeforeAfter: Bool
    public let splitPosition: Double
    public let isFitToWindow: Bool
    public let zoomScale: Double
    public let panOffset: CGSize
    public let showClipping: Bool
    public let isHoldingBefore: Bool
    public let maskOverlayImage: CIImage?

    public init(
        originalImage: CIImage?,
        renderedImage: CIImage?,
        renderRevision: Int = 0,
        showBeforeAfter: Bool,
        splitPosition: Double,
        isFitToWindow: Bool = true,
        zoomScale: Double = 1.0,
        panOffset: CGSize = .zero,
        showClipping: Bool = false,
        isHoldingBefore: Bool = false,
        maskOverlayImage: CIImage? = nil
    ) {
        self.originalImage = originalImage
        self.renderedImage = renderedImage
        self.renderRevision = renderRevision
        self.showBeforeAfter = showBeforeAfter
        self.splitPosition = splitPosition
        self.isFitToWindow = isFitToWindow
        self.zoomScale = zoomScale
        self.panOffset = panOffset
        self.showClipping = showClipping
        self.isHoldingBefore = isHoldingBefore
        self.maskOverlayImage = maskOverlayImage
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

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = MetalKernelLibrary.shared.device
        view.framebufferOnly = false
        view.autoResizeDrawable = true
        view.enableSetNeedsDisplay = false
        view.isPaused = true
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1.0)
        view.delegate = context.coordinator
        return view
    }

    public func updateNSView(_ nsView: MTKView, context: Context) {
        let c = context.coordinator
        let changed = c.needsRedraw(
            revision: renderRevision,
            beforeAfter: showBeforeAfter,
            split: splitPosition,
            fit: isFitToWindow,
            zoom: zoomScale,
            pan: panOffset,
            clipping: showClipping,
            holdingBefore: isHoldingBefore,
            hasMaskOverlay: maskOverlayImage != nil
        )
        guard changed else { return }
        c.originalImage = originalImage
        c.renderedImage = renderedImage
        c.showBeforeAfter = showBeforeAfter
        c.splitPosition = splitPosition
        c.isFitToWindow = isFitToWindow
        c.zoomScale = zoomScale
        c.panOffset = panOffset
        c.showClipping = showClipping
        c.isHoldingBefore = isHoldingBefore
        c.maskOverlayImage = maskOverlayImage
        if nsView.drawableSize.width > 0, nsView.drawableSize.height > 0 {
            nsView.draw()
        }
    }

    public final class Coordinator: NSObject, MTKViewDelegate {
        var originalImage: CIImage?
        var renderedImage: CIImage?
        var showBeforeAfter = false
        var splitPosition = 0.5
        var isFitToWindow = true
        var zoomScale = 1.0
        var panOffset: CGSize = .zero
        var showClipping = false
        var isHoldingBefore = false
        var maskOverlayImage: CIImage?
        private var lastRevision = -1
        private var lastBeforeAfter = false
        private var lastSplit = -1.0
        private var lastFit = true
        private var lastZoom = -1.0
        private var lastPan: CGSize = .zero
        private var lastClipping = false
        private var lastHoldingBefore = false
        private var lastHasMaskOverlay = false
        private let commandQueue = MetalKernelLibrary.shared.device?.makeCommandQueue()

        func needsRedraw(
            revision: Int,
            beforeAfter: Bool,
            split: Double,
            fit: Bool,
            zoom: Double,
            pan: CGSize,
            clipping: Bool,
            holdingBefore: Bool,
            hasMaskOverlay: Bool
        ) -> Bool {
            let changed = lastRevision != revision || lastBeforeAfter != beforeAfter
                || abs(lastSplit - split) > 0.001 || lastFit != fit
                || abs(lastZoom - zoom) > 0.001 || lastPan != pan
                || lastClipping != clipping || lastHoldingBefore != holdingBefore
                || lastHasMaskOverlay != hasMaskOverlay
            guard changed else { return false }
            lastRevision = revision
            lastBeforeAfter = beforeAfter
            lastSplit = split
            lastFit = fit
            lastZoom = zoom
            lastPan = pan
            lastClipping = clipping
            lastHoldingBefore = holdingBefore
            lastHasMaskOverlay = hasMaskOverlay
            return true
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            if size.width > 0, size.height > 0 { view.draw() }
        }

        public func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let cb = commandQueue?.makeCommandBuffer() else { return }
            let dstSize = view.drawableSize
            guard dstSize.width > 0, dstSize.height > 0 else { return }
            let bg = CIImage(color: CIColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1.0))
                .cropped(to: CGRect(origin: .zero, size: dstSize))
            var finalImage = bg
            if let baseAfter = isHoldingBefore ? originalImage : renderedImage {
                let target = showClipping ? ClippingOverlayStage.apply(baseAfter) : baseAfter
                let composed = composeImage(before: originalImage, after: target, dstSize: dstSize, viewBounds: view.bounds.size)
                finalImage = composed.composited(over: bg)
            }
            let cs = CGColorSpace(name: CGColorSpace.displayP3)!
            MetalKernelLibrary.shared.ciContext.render(
                finalImage,
                to: drawable.texture,
                commandBuffer: cb,
                bounds: CGRect(origin: .zero, size: dstSize),
                colorSpace: cs
            )
            cb.present(drawable)
            cb.commit()
        }

        private func composeImage(before: CIImage?, after: CIImage, dstSize: CGSize, viewBounds: CGSize) -> CIImage {
            let ext = after.extent
            guard ext.width > 0, ext.height > 0 else { return after }
            let backingScale = viewBounds.width > 0 ? dstSize.width / viewBounds.width : 1.0
            let scale = isFitToWindow
                ? min(dstSize.width / ext.width, dstSize.height / ext.height) * 0.94
                : zoomScale * backingScale
            let scaledW = ext.width * scale
            let scaledH = ext.height * scale
            let panX = isFitToWindow ? 0 : panOffset.width * backingScale
            let panY = isFitToWindow ? 0 : -panOffset.height * backingScale
            let tx = (dstSize.width - scaledW) * 0.5 + panX - ext.minX * scale
            let ty = (dstSize.height - scaledH) * 0.5 + panY - ext.minY * scale
            let xform = CGAffineTransform(translationX: tx, y: ty).scaledBy(x: scale, y: scale)
            var fitAfter = after.transformed(by: xform)
            if let overlay = maskOverlayImage {
                fitAfter = overlay.transformed(by: xform).composited(over: fitAfter)
            }
            guard showBeforeAfter, !isHoldingBefore, let before else { return fitAfter }
            let fitBefore = before.transformed(by: xform)
            let splitX = (dstSize.width - scaledW) * 0.5 + panX + scaledW * splitPosition
            let leftRect = CGRect(x: 0, y: 0, width: splitX, height: dstSize.height)
            let rightRect = CGRect(x: splitX, y: 0, width: dstSize.width - splitX, height: dstSize.height)
            return fitBefore.cropped(to: leftRect).composited(over: fitAfter.cropped(to: rightRect))
        }
    }
}
