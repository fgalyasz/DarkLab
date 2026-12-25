import AppKit
import CoreImage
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
    public let zoomActualSize: Bool

    public init(
        originalImage: CIImage?,
        renderedImage: CIImage?,
        renderRevision: Int = 0,
        showBeforeAfter: Bool,
        splitPosition: Double,
        zoomActualSize: Bool
    ) {
        self.originalImage = originalImage
        self.renderedImage = renderedImage
        self.renderRevision = renderRevision
        self.showBeforeAfter = showBeforeAfter
        self.splitPosition = splitPosition
        self.zoomActualSize = zoomActualSize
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
        let changed = c.lastDrawnRevision != renderRevision
            || c.lastBeforeAfter != showBeforeAfter
            || abs(c.lastSplit - splitPosition) > 0.001
            || c.lastZoom != zoomActualSize
        guard changed else { return }
        c.originalImage = originalImage
        c.renderedImage = renderedImage
        c.showBeforeAfter = showBeforeAfter
        c.splitPosition = splitPosition
        c.zoomActualSize = zoomActualSize
        c.lastDrawnRevision = renderRevision
        c.lastBeforeAfter = showBeforeAfter
        c.lastSplit = splitPosition
        c.lastZoom = zoomActualSize
        if nsView.drawableSize.width > 0, nsView.drawableSize.height > 0 {
            nsView.draw()
        }
    }

    public final class Coordinator: NSObject, MTKViewDelegate {
        var originalImage: CIImage?
        var renderedImage: CIImage?
        var showBeforeAfter = false
        var splitPosition = 0.5
        var zoomActualSize = false
        var lastDrawnRevision = -1
        var lastBeforeAfter = false
        var lastSplit = -1.0
        var lastZoom = false
        private let commandQueue = MetalKernelLibrary.shared.device?.makeCommandQueue()

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            if size.width > 0, size.height > 0 {
                view.draw()
            }
        }

        public func draw(in view: MTKView) {
            guard let drawable = view.currentDrawable,
                  let cb = commandQueue?.makeCommandBuffer() else { return }
            let dstSize = view.drawableSize
            guard dstSize.width > 0, dstSize.height > 0 else { return }
            let bg = CIImage(color: CIColor(red: 0.086, green: 0.086, blue: 0.098, alpha: 1.0))
                .cropped(to: CGRect(origin: .zero, size: dstSize))
            var finalImage = bg
            if let after = renderedImage {
                let composed = composeImage(before: originalImage, after: after, dstSize: dstSize)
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

        private func composeImage(before: CIImage?, after: CIImage, dstSize: CGSize) -> CIImage {
            let ext = after.extent
            guard ext.width > 0, ext.height > 0 else { return after }
            let scale = zoomActualSize ? 1.0 : min(dstSize.width / ext.width, dstSize.height / ext.height) * 0.94
            let scaledW = ext.width * scale
            let scaledH = ext.height * scale
            let tx = (dstSize.width - scaledW) * 0.5 - ext.minX * scale
            let ty = (dstSize.height - scaledH) * 0.5 - ext.minY * scale
            let xform = CGAffineTransform(translationX: tx, y: ty).scaledBy(x: scale, y: scale)
            let fitAfter = after.transformed(by: xform)
            guard showBeforeAfter, let before else { return fitAfter }
            let fitBefore = before.transformed(by: xform)
            let splitX = (dstSize.width - scaledW) * 0.5 + scaledW * splitPosition
            let leftRect = CGRect(x: 0, y: 0, width: splitX, height: dstSize.height)
            let rightRect = CGRect(x: splitX, y: 0, width: dstSize.width - splitX, height: dstSize.height)
            return fitBefore.cropped(to: leftRect).composited(over: fitAfter.cropped(to: rightRect))
        }
    }
}
