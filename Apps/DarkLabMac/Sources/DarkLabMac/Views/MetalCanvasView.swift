import AppKit
import CoreImage
import DarkLabCore
import DarkLabRender
import Metal
import MetalKit
import SwiftUI

public struct HistogramOverlayView: View {
    public let histogram: RGBHistogram
    public let sampledRGB: (Int, Int, Int)?

    public init(histogram: RGBHistogram, sampledRGB: (Int, Int, Int)? = nil) {
        self.histogram = histogram
        self.sampledRGB = sampledRGB
    }

    private var readoutRGB: (Int, Int, Int) {
        sampledRGB ?? (histogram.meanRed, histogram.meanGreen, histogram.meanBlue)
    }

    public var body: some View {
        let curves = HistogramCurveMath.normalize(red: histogram.red, green: histogram.green, blue: histogram.blue)
        let rgb = readoutRGB
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                Canvas { ctx, size in
                    drawPhotomatorHistogram(ctx: ctx, size: size, curves: curves)
                }
                .frame(width: 204, height: 74)
                .padding(.top, 8)
                .padding(.horizontal, 6)
                clippingIndicators
            }
            Divider().overlay(.white.opacity(0.14))
            HStack(spacing: 14) {
                Text("R: \(rgb.0)")
                Text("G: \(rgb.1)")
                Text("B: \(rgb.2)")
            }
            .frame(width: 216, height: 22)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(.primary.opacity(0.88))
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.14), lineWidth: 1))
    }

    @ViewBuilder
    private var clippingIndicators: some View {
        HStack {
            Circle()
                .fill(histogram.shadowClippedRatio > 0.01 ? Color.blue.opacity(0.85) : .clear)
                .frame(width: 5, height: 5)
            Spacer()
            Circle()
                .fill(histogram.highlightClippedRatio > 0.01 ? Color.red.opacity(0.85) : .clear)
                .frame(width: 5, height: 5)
        }
        .padding(.horizontal, 7)
        .padding(.top, 5)
    }

    private func drawPhotomatorHistogram(ctx: GraphicsContext, size: CGSize, curves: NormalizedRGBCurves) {
        drawFilledChannel(ctx: ctx, size: size, values: curves.overlap, color: Color.gray.opacity(0.45))
        drawFilledChannel(ctx: ctx, size: size, values: curves.red, color: Color(red: 1.0, green: 0.27, blue: 0.23).opacity(0.24))
        drawFilledChannel(ctx: ctx, size: size, values: curves.green, color: Color(red: 0.22, green: 0.84, blue: 0.35).opacity(0.24))
        drawFilledChannel(ctx: ctx, size: size, values: curves.blue, color: Color(red: 0.16, green: 0.56, blue: 1.0).opacity(0.26))
        drawStrokedChannel(ctx: ctx, size: size, values: curves.red, color: Color(red: 1.0, green: 0.32, blue: 0.26).opacity(0.95))
        drawStrokedChannel(ctx: ctx, size: size, values: curves.green, color: Color(red: 0.25, green: 0.86, blue: 0.38).opacity(0.92))
        drawStrokedChannel(ctx: ctx, size: size, values: curves.blue, color: Color(red: 0.22, green: 0.62, blue: 1.0).opacity(0.95))
    }

    private func drawFilledChannel(ctx: GraphicsContext, size: CGSize, values: [Double], color: Color) {
        guard values.count > 1 else { return }
        var path = contourPath(size: size, values: values)
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.addLine(to: CGPoint(x: 0, y: size.height))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    private func drawStrokedChannel(ctx: GraphicsContext, size: CGSize, values: [Double], color: Color) {
        guard values.count > 1 else { return }
        ctx.stroke(contourPath(size: size, values: values), with: .color(color), lineWidth: 1.25)
    }

    private func contourPath(size: CGSize, values: [Double]) -> Path {
        var path = Path()
        let denom = CGFloat(max(values.count - 1, 1))
        for (i, v) in values.enumerated() {
            let x = CGFloat(i) / denom * size.width
            let y = size.height - CGFloat(v) * (size.height - 2)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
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
    public let logicalImageSize: CGSize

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
        viewSize: CGSize = .zero,
        logicalImageSize: CGSize = .zero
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
        self.logicalImageSize = logicalImageSize
    }

    public static func displayedImageRect(
        imageSize: CGSize,
        viewSize: CGSize,
        isFitToWindow: Bool,
        zoomScale: Double,
        panOffset: CGSize,
        backingScale: Double = 1.0
    ) -> CGRect {
        CanvasViewportMath.displayedImageRect(
            imageSize: imageSize,
            viewSize: viewSize,
            isFitToWindow: isFitToWindow,
            zoomScale: zoomScale,
            panOffset: panOffset,
            backingScale: backingScale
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
            viewSize: effectiveSize,
            logicalImageSize: logicalImageSize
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
        c.logicalImageSize = logicalImageSize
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
        var logicalImageSize: CGSize = .zero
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
        private var lastLogicalImageSize: CGSize = .zero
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
            viewSize: CGSize = .zero,
            logicalImageSize: CGSize = .zero
        ) -> Bool {
            let changed = lastRevision != revision || lastBeforeAfter != beforeAfter
                || abs(lastSplit - split) > 0.001 || lastFit != fit
                || abs(lastZoom - zoom) > 0.001 || lastPan != pan
                || lastClipping != clipping || lastHoldingBefore != holdingBefore
                || lastHasMaskOverlay != hasMaskOverlay
                || abs(lastViewSize.width - viewSize.width) > 0.5
                || abs(lastViewSize.height - viewSize.height) > 0.5
                || abs(lastLogicalImageSize.width - logicalImageSize.width) > 0.5
                || abs(lastLogicalImageSize.height - logicalImageSize.height) > 0.5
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
            lastLogicalImageSize = logicalImageSize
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
            let targetLogical = (logicalImageSize.width > 0 && logicalImageSize.height > 0) ? logicalImageSize : ext.size
            let xform = CanvasViewportMath.renderTransform(
                imageExtent: ext,
                logicalPixelSize: targetLogical,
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
                logicalPixelSize: targetLogical,
                drawableSize: texSize,
                viewSize: viewSize,
                isFitToWindow: isFitToWindow,
                zoomScale: zoomScale,
                panOffset: panOffset
            )
            let fitBefore = before.transformed(by: beforeXform)
            let pxPerPtX = viewSize.width > 0 ? texSize.width / viewSize.width : 1.0
            let displayed = CanvasViewportMath.displayedImageRect(
                imageSize: targetLogical,
                viewSize: viewSize,
                isFitToWindow: isFitToWindow,
                zoomScale: zoomScale,
                panOffset: panOffset,
                backingScale: max(pxPerPtX, 1.0)
            )
            let splitX = (displayed.minX + displayed.width * splitPosition) * pxPerPtX
            let leftRect = CGRect(x: 0, y: 0, width: splitX, height: texSize.height)
            let rightRect = CGRect(x: splitX, y: 0, width: max(0, texSize.width - splitX), height: texSize.height)
            return fitBefore.cropped(to: leftRect).composited(over: fitAfter.cropped(to: rightRect))
        }
    }
}
