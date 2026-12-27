import DarkLabCore
import DarkLabRender
import SwiftUI

public struct DevelopCanvasContainerView: View {
    @Environment(\.displayScale) private var displayScale
    @Bindable var vm: StudioViewModel
    @State private var dragStartPan: CGSize?
    @State private var pinchBaseZoom: Double?
    @State private var eyedropperPreviewRGB: (Double, Double, Double)?

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var displayedCI: CIImage? {
        vm.isCropMode ? (vm.uncroppedRenderedCI ?? vm.renderedCI) : vm.renderedCI
    }

    public var body: some View {
        GeometryReader { geo in
            let backingScale = max(Double(displayScale), 1.0)
            let logicalSize = vm.logicalDisplayedImageSize
            let imageRect = MetalCanvasView.displayedImageRect(
                imageSize: logicalSize,
                viewSize: geo.size,
                isFitToWindow: vm.isFitToWindow,
                zoomScale: vm.zoomScale,
                panOffset: vm.panOffset,
                backingScale: backingScale
            )
            ZStack(alignment: .topLeading) {
                MetalCanvasView(
                    originalImage: vm.activePreviewCI ?? vm.activeOriginalCI,
                    renderedImage: displayedCI,
                    renderRevision: vm.renderRevision,
                    showBeforeAfter: vm.showBeforeAfter,
                    splitPosition: vm.splitPosition,
                    isFitToWindow: vm.isFitToWindow,
                    zoomScale: vm.zoomScale,
                    panOffset: vm.panOffset,
                    showClipping: vm.showClipping,
                    isHoldingBefore: vm.isHoldingBefore,
                    maskOverlayImage: vm.activeMaskOverlayCI,
                    viewSize: geo.size,
                    logicalImageSize: logicalSize
                )
                .frame(width: geo.size.width, height: geo.size.height)
                .gesture(panGesture(imageSize: logicalSize, viewSize: geo.size, backingScale: backingScale))
                .simultaneousGesture(magnificationGesture)
                .onContinuousHover { phase in updateHoveredRGB(phase: phase, imageRect: imageRect) }
                .onTapGesture(count: 2) {
                    if vm.isFitToWindow { vm.zoom100() } else { vm.zoomFit() }
                }

                if vm.isCropMode, vm.activeRecipe.enabledSections.geometry, imageRect.width > 10, imageRect.height > 10 {
                    CropOverlayView(vm: vm, imageRect: imageRect)
                }

                if (vm.isStraightenMode || vm.isAdjustingStraightenSlider),
                   vm.activeRecipe.enabledSections.straighten,
                   imageRect.width > 10, imageRect.height > 10 {
                    StraightenOverlayView(vm: vm, imageRect: imageRect)
                }

                if vm.activeRecipe.enabledSections.masks, !vm.isCropMode, !vm.isStraightenMode, !vm.isEyedropperActive, imageRect.width > 10, imageRect.height > 10 {
                    MaskCanvasOverlayView(vm: vm, imageRect: imageRect)
                }

                if vm.activeRecipe.portraitDepth.isEnabled, !vm.isCropMode, !vm.isStraightenMode, !vm.isEyedropperActive, imageRect.width > 10, imageRect.height > 10 {
                    PortraitFocusOverlayView(vm: vm, imageRect: imageRect)
                }

                if vm.isEyedropperActive, imageRect.width > 10, imageRect.height > 10 {
                    eyedropperHitLayer(imageRect: imageRect)
                }

                FloatingHistogramAnchorBridge(vm: vm, isVisible: vm.workspaceMode == .develop && vm.showHistogramWindow)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)

                VStack {
                    Spacer()
                    HStack {
                        zoomPill
                        Spacer()
                    }
                }
                .padding(14)
            }
            .onAppear { vm.updateCanvasMetrics(viewSize: geo.size, backingScale: backingScale) }
            .onChange(of: geo.size) { _, newSize in vm.updateCanvasMetrics(viewSize: newSize, backingScale: backingScale) }
            .onChange(of: displayScale) { _, newScale in vm.updateCanvasMetrics(viewSize: geo.size, backingScale: Double(newScale)) }
        }
    }

    private func updateHoveredRGB(phase: HoverPhase, imageRect: CGRect) {
        guard case .active(let loc) = phase,
              imageRect.contains(loc),
              let src = displayedCI ?? vm.activePreviewCI ?? vm.activeOriginalCI else {
            vm.hoveredRGB = nil
            return
        }
        let nx = min(max((loc.x - imageRect.minX) / max(imageRect.width, 1), 0), 1)
        let ny = min(max((loc.y - imageRect.minY) / max(imageRect.height, 1), 0), 1)
        guard let rgb = PixelColorSampler.sampleSRGB(from: src, normalizedPoint: CGPoint(x: nx, y: ny)) else {
            vm.hoveredRGB = nil
            return
        }
        vm.hoveredRGB = SampledRGB.fromUnit(r: rgb.0, g: rgb.1, b: rgb.2)
    }

    private func panGesture(imageSize: CGSize, viewSize: CGSize, backingScale: Double) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard !vm.isFitToWindow, !vm.isCropMode, !vm.isStraightenMode, !vm.isEyedropperActive else { return }
                let start = dragStartPan ?? vm.panOffset
                if dragStartPan == nil { dragStartPan = start }
                let raw = CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height)
                vm.panOffset = CanvasViewportMath.clampPan(offset: raw, imageSize: imageSize, viewSize: viewSize, scale: vm.zoomScale, backingScale: backingScale)
            }
            .onEnded { _ in dragStartPan = nil }
    }

    private var magnificationGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                let base = pinchBaseZoom ?? vm.effectiveZoomScale
                if pinchBaseZoom == nil { pinchBaseZoom = base }
                vm.setZoom(base * Double(value))
            }
            .onEnded { _ in pinchBaseZoom = nil }
    }

    private func eyedropperHitLayer(imageRect: CGRect) -> some View {
        ZStack {
            CanvasCursorOverlay(cursor: EyedropperCursor.makeCursor())
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)

            Color.clear
                .contentShape(Rectangle())
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        let nx = min(max(loc.x / max(imageRect.width, 1), 0), 1)
                        let ny = min(max(loc.y / max(imageRect.height, 1), 0), 1)
                        if let src = vm.renderedCI ?? vm.activePreviewCI ?? vm.activeOriginalCI {
                            eyedropperPreviewRGB = PixelColorSampler.sampleSRGB(from: src, normalizedPoint: CGPoint(x: nx, y: ny))
                        }
                    case .ended:
                        eyedropperPreviewRGB = nil
                    }
                }
                .onTapGesture { location in
                    let nx = min(max(location.x / max(imageRect.width, 1), 0), 1)
                    let ny = min(max(location.y / max(imageRect.height, 1), 0), 1)
                    eyedropperPreviewRGB = nil
                    vm.applyEyedropper(at: CGPoint(x: nx, y: ny))
                }
        }
        .overlay(alignment: .top) {
            HStack(spacing: 8) {
                if let rgb = eyedropperPreviewRGB {
                    Circle()
                        .fill(Color(red: rgb.0, green: rgb.1, blue: rgb.2))
                        .frame(width: 14, height: 14)
                        .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
                }
                Image(systemName: "eyedropper")
                Text("Click a neutral gray area for White Balance")
                    .font(.caption.bold())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 14)
        }
    }

    private var zoomPill: some View {
        HStack(spacing: 6) {
            Button("-") { vm.zoomOut() }
            Button("Fit") { vm.zoomFit() }
                .foregroundStyle(vm.isFitToWindow ? Color.accentColor : .primary)
            Button("50%") { vm.setZoom(0.5) }
                .foregroundStyle(!vm.isFitToWindow && abs(vm.zoomScale - 0.5) < 0.01 ? Color.accentColor : .primary)
            Button("100%") { vm.zoom100() }
                .foregroundStyle(!vm.isFitToWindow && abs(vm.zoomScale - 1.0) < 0.01 ? Color.accentColor : .primary)
            Button("200%") { vm.setZoom(2.0) }
                .foregroundStyle(!vm.isFitToWindow && abs(vm.zoomScale - 2.0) < 0.01 ? Color.accentColor : .primary)
            Button("+") { vm.zoomIn() }
            Text("\(Int((vm.effectiveZoomScale * 100).rounded()))%")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.borderless)
        .font(.caption2.bold())
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
    }
}

public struct CropOverlayView: View {
    @Bindable var vm: StudioViewModel
    public let imageRect: CGRect
    @State private var dragStartRect: CropRect?

    public init(vm: StudioViewModel, imageRect: CGRect) {
        self.vm = vm
        self.imageRect = imageRect
    }

    public var body: some View {
        let c = vm.activeRecipe.geometry.cropRect
        let cropFrame = CGRect(
            x: imageRect.minX + c.x * imageRect.width,
            y: imageRect.minY + c.y * imageRect.height,
            width: max(c.width * imageRect.width, 8),
            height: max(c.height * imageRect.height, 8)
        )
        ZStack {
            Canvas { ctx, size in
                var outer = Path(CGRect(origin: .zero, size: size))
                outer.addRect(cropFrame)
                ctx.fill(outer, with: .color(.black.opacity(0.55)), style: FillStyle(eoFill: true))
                ctx.stroke(Path(cropFrame), with: .color(.white), lineWidth: 1.5)
                drawThirdsGrid(ctx: ctx, rect: cropFrame)
            }
            .allowsHitTesting(false)

            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .frame(width: cropFrame.width, height: cropFrame.height)
                .position(x: cropFrame.midX, y: cropFrame.midY)
                .gesture(handleDrag(.move))

            handleDot(.topLeft, x: cropFrame.minX, y: cropFrame.minY)
            handleDot(.topRight, x: cropFrame.maxX, y: cropFrame.minY)
            handleDot(.bottomLeft, x: cropFrame.minX, y: cropFrame.maxY)
            handleDot(.bottomRight, x: cropFrame.maxX, y: cropFrame.maxY)
            handleDot(.top, x: cropFrame.midX, y: cropFrame.minY)
            handleDot(.bottom, x: cropFrame.midX, y: cropFrame.maxY)
            handleDot(.left, x: cropFrame.minX, y: cropFrame.midY)
            handleDot(.right, x: cropFrame.maxX, y: cropFrame.midY)

            VStack {
                Spacer()
                HStack(spacing: 10) {
                    Button("Reset") { vm.resetGeometry() }
                    Button("Done") { vm.isCropMode = false }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.small)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 14)
            }
        }
    }

    private func handleDot(_ handle: CropHandle, x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(Color.white)
            .frame(width: 10, height: 10)
            .overlay(Circle().stroke(Color.black.opacity(0.6), lineWidth: 1))
            .position(x: x, y: y)
            .gesture(handleDrag(handle))
    }

    private func handleDrag(_ handle: CropHandle) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let base = dragStartRect ?? vm.activeRecipe.geometry.cropRect
                if dragStartRect == nil { dragStartRect = base }
                let dx = Double(value.translation.width / max(imageRect.width, 1))
                let dy = Double(value.translation.height / max(imageRect.height, 1))
                let imgAspect = Double(imageRect.width / max(imageRect.height, 1))
                let locked = aspectValue(vm.activeRecipe.geometry.aspectRatioPreset)
                var r = vm.activeRecipe
                r.geometry.cropRect = CanvasViewportMath.resizedCrop(
                    base,
                    handle: handle,
                    deltaX: dx,
                    deltaY: dy,
                    lockedAspect: locked,
                    imageAspect: imgAspect
                )
                vm.previewRecipe(r)
            }
            .onEnded { _ in
                dragStartRect = nil
                let c = vm.activeRecipe.geometry.cropRect
                vm.commitRecipeAction(
                    label: "Crop",
                    detail: String(format: "%.0f%%×%.0f%%", c.width * 100, c.height * 100),
                    actionKind: .geometry
                )
            }
    }

    private func drawThirdsGrid(ctx: GraphicsContext, rect: CGRect) {
        var grid = Path()
        for i in 1...2 {
            let x = rect.minX + rect.width * CGFloat(i) / 3.0
            grid.move(to: CGPoint(x: x, y: rect.minY))
            grid.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + rect.height * CGFloat(i) / 3.0
            grid.move(to: CGPoint(x: rect.minX, y: y))
            grid.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.45)), lineWidth: 0.75)
    }

    private func aspectValue(_ preset: AspectRatioPreset) -> Double? {
        switch preset {
        case .ratio4x5: return 0.8
        case .ratio3x2: return 1.5
        case .ratio1x1: return 1.0
        case .ratio16x9: return 16.0 / 9.0
        case .ratio5x4: return 1.25
        case .original, .custom: return nil
        }
    }
}

public struct PortraitFocusOverlayView: View {
    @Bindable var vm: StudioViewModel
    public let imageRect: CGRect

    public init(vm: StudioViewModel, imageRect: CGRect) {
        self.vm = vm
        self.imageRect = imageRect
    }

    public var body: some View {
        let fx = imageRect.minX + vm.activeRecipe.portraitDepth.focusPointX * imageRect.width
        let fy = imageRect.minY + vm.activeRecipe.portraitDepth.focusPointY * imageRect.height
        ZStack {
            if vm.isPickingPortraitFocus {
                CanvasCursorOverlay(cursor: .crosshair)
                    .frame(width: imageRect.width, height: imageRect.height)
                    .position(x: imageRect.midX, y: imageRect.midY)

                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: imageRect.width, height: imageRect.height)
                    .position(x: imageRect.midX, y: imageRect.midY)
                    .onTapGesture { loc in
                        let nx = min(max(loc.x / max(imageRect.width, 1), 0), 1)
                        let ny = min(max(loc.y / max(imageRect.height, 1), 0), 1)
                        vm.setPortraitFocusPoint(CGPoint(x: nx, y: ny), recordHistoryNow: true)
                    }
                    .overlay(alignment: .top) {
                        Text("Click or drag anywhere to set Portrait Focus")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.top, 14)
                    }
            }

            ZStack {
                Circle()
                    .stroke(Color(red: 0.95, green: 0.72, blue: 0.25), lineWidth: 2)
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(Color(red: 0.95, green: 0.72, blue: 0.25))
                    .frame(width: 6, height: 6)
            }
            .shadow(color: .black.opacity(0.65), radius: 2)
            .position(x: fx, y: fy)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { val in
                        let nx = (val.location.x - imageRect.minX) / max(imageRect.width, 1)
                        let ny = (val.location.y - imageRect.minY) / max(imageRect.height, 1)
                        var r = vm.activeRecipe
                        r.portraitDepth.isEnabled = true
                        r.portraitDepth.focusPointX = min(max(Double(nx), 0), 1)
                        r.portraitDepth.focusPointY = min(max(Double(ny), 0), 1)
                        vm.previewRecipe(r)
                    }
                    .onEnded { val in
                        let nx = (val.location.x - imageRect.minX) / max(imageRect.width, 1)
                        let ny = (val.location.y - imageRect.minY) / max(imageRect.height, 1)
                        vm.setPortraitFocusPoint(CGPoint(x: nx, y: ny), recordHistoryNow: true)
                    }
            )
        }
    }
}
