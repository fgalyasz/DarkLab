import DarkLabCore
import SwiftUI

public struct StraightenOverlayView: View {
    private static let canvasSpaceName = "darklab.straighten.canvas"
    @Bindable var vm: StudioViewModel
    public let imageRect: CGRect
    @State private var lineStart: CGPoint?
    @State private var lineEnd: CGPoint?

    public init(vm: StudioViewModel, imageRect: CGRect) {
        self.vm = vm
        self.imageRect = imageRect
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            alignmentGrid
            if vm.isStraightenMode {
                referenceLineLayer
                topHintBadge
                bottomHudBar
            }
        }
        .coordinateSpace(name: Self.canvasSpaceName)
    }

    private var alignmentGrid: some View {
        Canvas { ctx, _ in
            var minor = Path()
            for i in 1..<8 {
                let x = imageRect.minX + imageRect.width * CGFloat(i) / 8.0
                minor.move(to: CGPoint(x: x, y: imageRect.minY))
                minor.addLine(to: CGPoint(x: x, y: imageRect.maxY))
                let y = imageRect.minY + imageRect.height * CGFloat(i) / 8.0
                minor.move(to: CGPoint(x: imageRect.minX, y: y))
                minor.addLine(to: CGPoint(x: imageRect.maxX, y: y))
            }
            ctx.stroke(minor, with: .color(.white.opacity(0.24)), lineWidth: 0.75)
            drawCenterAxes(ctx: ctx)
            drawReferenceLine(ctx: ctx)
        }
        .allowsHitTesting(false)
    }

    private func drawCenterAxes(ctx: GraphicsContext) {
        var axes = Path()
        axes.move(to: CGPoint(x: imageRect.minX, y: imageRect.midY))
        axes.addLine(to: CGPoint(x: imageRect.maxX, y: imageRect.midY))
        axes.move(to: CGPoint(x: imageRect.midX, y: imageRect.minY))
        axes.addLine(to: CGPoint(x: imageRect.midX, y: imageRect.maxY))
        ctx.stroke(axes, with: .color(Color(red: 0.92, green: 0.75, blue: 0.38).opacity(0.65)), lineWidth: 1.0)
    }

    private func drawReferenceLine(ctx: GraphicsContext) {
        guard let start = lineStart, let end = lineEnd else { return }
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        let gold = Color(red: 0.95, green: 0.76, blue: 0.32)
        ctx.stroke(line, with: .color(gold), lineWidth: 2.0)
        for pt in [start, end] {
            let dot = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
            ctx.fill(Path(ellipseIn: dot), with: .color(gold))
        }
    }

    private var referenceLineLayer: some View {
        ZStack(alignment: .topLeading) {
            CanvasCursorOverlay(cursor: .crosshair)
                .frame(width: imageRect.width, height: imageRect.height)
                .position(x: imageRect.midX, y: imageRect.midY)
            Color.clear
                .contentShape(Rectangle())
                .gesture(levelDragGesture)
            liveAngleBadge
        }
    }

    @ViewBuilder
    private var liveAngleBadge: some View {
        if let start = lineStart, let end = lineEnd,
           let delta = StraightenMath.referenceLineDeltaDegrees(from: start, to: end) {
            Text(String(format: "%+.1f°", delta))
                .font(.caption.monospaced().bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .position(x: (start.x + end.x) * 0.5, y: max(imageRect.minY + 18, (start.y + end.y) * 0.5 - 18))
        }
    }

    private var levelDragGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.canvasSpaceName))
            .onChanged { value in
                guard imageRect.contains(value.startLocation) else { return }
                lineStart = StraightenMath.clampPoint(value.startLocation, to: imageRect)
                lineEnd = StraightenMath.clampPoint(value.location, to: imageRect)
            }
            .onEnded { value in
                guard imageRect.contains(value.startLocation) else {
                    lineStart = nil; lineEnd = nil; return
                }
                let start = StraightenMath.clampPoint(value.startLocation, to: imageRect)
                let end = StraightenMath.clampPoint(value.location, to: imageRect)
                lineStart = nil
                lineEnd = nil
                vm.applyStraightenReferenceLine(from: start, to: end)
            }
    }

    private var topHintBadge: some View {
        VStack {
            Text("Drag along a horizon or vertical edge to level")
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 14)
            Spacer()
        }
    }

    private var bottomHudBar: some View {
        VStack {
            Spacer()
            HStack(spacing: 10) {
                Text(String(format: "%+.1f°", vm.activeRecipe.geometry.straightenAngle))
                    .font(.caption.monospaced().bold())
                    .frame(width: 52)
                Slider(
                    value: Binding(
                        get: { vm.activeRecipe.geometry.straightenAngle },
                        set: { vm.setStraightenAngle($0, commit: false) }
                    ),
                    in: StraightenMath.angleRange,
                    onEditingChanged: { editing in
                        if !editing {
                            vm.commitRecipeAction(
                                label: "Straighten",
                                detail: String(format: "%+.1f°", vm.activeRecipe.geometry.straightenAngle),
                                actionKind: .straighten
                            )
                        }
                    }
                )
                .frame(width: 140)
                .controlSize(.mini)
                Button("Auto") { Task { await vm.runAutoStraighten() } }
                Button("Reset") { vm.resetStraighten() }
                Button("Done") { vm.isStraightenMode = false }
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
