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

public final class DarkLabMTKView: MTKView {
    public func syncDrawableSize(for size: CGSize? = nil) {
        let targetBounds = size ?? bounds.size
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        layer?.contentsScale = scale
        let targetPx = CanvasViewportMath.pixelDrawableSize(viewSize: targetBounds, backingScale: scale)
        guard targetPx.width > 0, targetPx.height > 0 else { return }
        if abs(drawableSize.width - targetPx.width) > 0.5 || abs(drawableSize.height - targetPx.height) > 0.5 {
            drawableSize = targetPx
        }
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncDrawableSize(for: newSize)
        needsDisplay = true
    }

    public override func layout() {
        super.layout()
        syncDrawableSize()
        needsDisplay = true
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncDrawableSize()
        needsDisplay = true
    }

    public override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        syncDrawableSize()
        needsDisplay = true
    }

    public override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        syncDrawableSize()
        needsDisplay = true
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
    public let viewSize: CGSize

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
        maskOverlayImage: CIImage? = nil,
        viewSize: CGSize = .zero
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
        self.viewSize = viewSize
    }

    public static func displayedImageRect(
        imageSize: CGSize,
        viewSize: CGSize,
        isFitToWindow: Bool,
        zoomScale: Double,
        panOffset: CGSize
    ) -> CGRect {
        CanvasViewportMath.displayedImageRect(
            imageSize: imageSize,
            viewSize: viewSize,
            isFitToWindow: isFitToWindow,
            zoomScale: zoomScale,
            panOffset: panOffset
        )
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeNSView(context: Context) -> DarkLabMTKView {
        let view = DarkLabMTKView()
        view.device = MetalKernelLibrary.shared.device
        view.framebufferOnly = false
        view.autoResizeDrawable = false
        view.enableSetNeedsDisplay = true
        view.isPaused = true
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1.0)
        view.delegate = context.coordinator
        return view
    }

    public func updateNSView(_ nsView: DarkLabMTKView, context: Context) {
        let effectiveSize = (viewSize.width > 0 && viewSize.height > 0) ? viewSize : nsView.bounds.size
        nsView.syncDrawableSize(for: effectiveSize)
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
            hasMaskOverlay: maskOverlayImage != nil,
            viewSize: effectiveSize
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
        nsView.needsDisplay = true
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
        private var lastViewSize: CGSize = .zero
        private let commandQueue = MetalKernelLibrary.shared.device?.makeCommandQueue()

        public func needsRedraw(
            revision: Int,
            beforeAfter: Bool,
            split: Double,
            fit: Bool,
            zoom: Double,
            pan: CGSize,
            clipping: Bool,
            holdingBefore: Bool,
            hasMaskOverlay: Bool,
            viewSize: CGSize = .zero
        ) -> Bool {
            let changed = lastRevision != revision || lastBeforeAfter != beforeAfter
                || abs(lastSplit - split) > 0.001 || lastFit != fit
                || abs(lastZoom - zoom) > 0.001 || lastPan != pan
                || lastClipping != clipping || lastHoldingBefore != holdingBefore
                || lastHasMaskOverlay != hasMaskOverlay
                || abs(lastViewSize.width - viewSize.width) > 0.5
                || abs(lastViewSize.height - viewSize.height) > 0.5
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
            lastViewSize = viewSize
            return true
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            if size.width > 0, size.height > 0 { view.needsDisplay = true }
        }

        public func draw(in view: MTKView) {
            if let dlView = view as? DarkLabMTKView { dlView.syncDrawableSize() }
            guard let drawable = view.currentDrawable,
                  let cb = commandQueue?.makeCommandBuffer() else { return }
            let texSize = CGSize(width: drawable.texture.width, height: drawable.texture.height)
            guard texSize.width > 0, texSize.height > 0 else { return }
            let viewSize = (view.bounds.width > 0 && view.bounds.height > 0) ? view.bounds.size : texSize
            let bg = CIImage(color: CIColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1.0))
                .cropped(to: CGRect(origin: .zero, size: texSize))
            var finalImage = bg
            if let baseAfter = isHoldingBefore ? originalImage : renderedImage {
                let target = showClipping ? ClippingOverlayStage.apply(baseAfter) : baseAfter
                let composed = composeImage(before: originalImage, after: target, texSize: texSize, viewSize: viewSize)
                finalImage = composed.composited(over: bg)
            }
            let cs = CGColorSpace(name: CGColorSpace.displayP3)!
            MetalKernelLibrary.shared.ciContext.render(
                finalImage,
                to: drawable.texture,
                commandBuffer: cb,
                bounds: CGRect(origin: .zero, size: texSize),
                colorSpace: cs
            )
            cb.present(drawable)
            cb.commit()
        }

        private func composeImage(before: CIImage?, after: CIImage, texSize: CGSize, viewSize: CGSize) -> CIImage {
            let ext = after.extent
            guard ext.width > 0, ext.height > 0 else { return after }
            let xform = CanvasViewportMath.renderTransform(
                imageExtent: ext,
                drawableSize: texSize,
                viewSize: viewSize,
                isFitToWindow: isFitToWindow,
                zoomScale: zoomScale,
                panOffset: panOffset
            )
            var fitAfter = after.transformed(by: xform)
            if let overlay = maskOverlayImage {
                fitAfter = overlay.transformed(by: xform).composited(over: fitAfter)
            }
            guard showBeforeAfter, !isHoldingBefore, let before, before.extent.width > 0, before.extent.height > 0 else {
                return fitAfter
            }
            let beforeXform = CanvasViewportMath.renderTransform(
                imageExtent: before.extent,
                drawableSize: texSize,
                viewSize: viewSize,
                isFitToWindow: isFitToWindow,
                zoomScale: zoomScale,
                panOffset: panOffset
            )
            let fitBefore = before.transformed(by: beforeXform)
            let displayed = CanvasViewportMath.displayedImageRect(
                imageSize: ext.size,
                viewSize: viewSize,
                isFitToWindow: isFitToWindow,
                zoomScale: zoomScale,
                panOffset: panOffset
            )
            let pxPerPtX = viewSize.width > 0 ? texSize.width / viewSize.width : 1.0
            let splitX = (displayed.minX + displayed.width * splitPosition) * pxPerPtX
            let leftRect = CGRect(x: 0, y: 0, width: splitX, height: texSize.height)
            let rightRect = CGRect(x: splitX, y: 0, width: max(0, texSize.width - splitX), height: texSize.height)
            return fitBefore.cropped(to: leftRect).composited(over: fitAfter.cropped(to: rightRect))
        }
    }
}
