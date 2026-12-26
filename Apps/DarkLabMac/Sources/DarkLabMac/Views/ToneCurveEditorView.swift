import DarkLabCore
import DarkLabRender
import SwiftUI

public enum ToneCurveChannel: String, CaseIterable, Sendable {
    case rgb = "RGB"
    case red = "R"
    case green = "G"
    case blue = "B"

    var color: Color {
        switch self {
        case .rgb: return .white
        case .red: return .red
        case .green: return .green
        case .blue: return .blue
        }
    }
}

public struct ToneCurveEditorView: View {
    @Bindable var vm: StudioViewModel
    @State private var channel: ToneCurveChannel = .rgb
    @State private var draggingIndex: Int?

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Channel", selection: $channel) {
                    ForEach(ToneCurveChannel.allCases, id: \.self) { ch in
                        Text(ch.rawValue).tag(ch)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
                Button("Reset") { resetCurrentChannel() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            curveCanvas
            parametricSliders
        }
    }

    private var curveCanvas: some View {
        let pts = currentPoints
        let lut = SplineCurveEvaluator.evaluateLUT(points: pts, samples: 64)
        return GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.black.opacity(0.35))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.14), lineWidth: 1))
                Canvas { ctx, size in
                    drawGrid(ctx: ctx, size: size)
                    drawHistogramBackdrop(ctx: ctx, size: size)
                    drawCurve(ctx: ctx, size: size, lut: lut)
                }
                .allowsHitTesting(false)

                ForEach(Array(pts.enumerated()), id: \.offset) { idx, pt in
                    Circle()
                        .fill(channel.color)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().stroke(Color.black.opacity(0.7), lineWidth: 1))
                        .position(x: pt.x * w, y: (1.0 - pt.y) * h)
                        .onTapGesture(count: 2) {
                            setPoints(SplineCurveEvaluator.removePoint(at: idx, from: pts), recordHistory: true)
                        }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let nx = min(max(value.location.x / max(w, 1), 0), 1)
                        let ny = min(max(1.0 - value.location.y / max(h, 1), 0), 1)
                        let updated = SplineCurveEvaluator.upsertPoint(CurvePoint(x: nx, y: ny), in: currentPoints, threshold: 0.05)
                        setPoints(updated, recordHistory: false)
                    }
                    .onEnded { _ in
                        vm.commitRecipeAction(label: "Tone Curve \(channel.rawValue)", detail: "\(currentPoints.count) pts", actionKind: .toneCurve)
                    }
            )
        }
        .frame(width: 256, height: 156)
    }

    private var parametricSliders: some View {
        VStack(spacing: 4) {
            compactSlider("Shadows Lift", label: "Curve Shadows Lift", keyPath: \.toneCurve.shadowsLift, range: 0...0.35)
            compactSlider("Darks", label: "Curve Darks", keyPath: \.toneCurve.darks, range: -0.5...0.5)
            compactSlider("Lights", label: "Curve Lights", keyPath: \.toneCurve.lights, range: -0.5...0.5)
            compactSlider("Highlights", label: "Curve Highlights", keyPath: \.toneCurve.highlightsLift, range: -0.35...0.35)
        }
    }

    private func compactSlider(_ title: String, label: String, keyPath: WritableKeyPath<EditRecipe, Double>, range: ClosedRange<Double>) -> some View {
        let binding = Binding<Double>(
            get: { vm.activeRecipe[keyPath: keyPath] },
            set: { val in
                var r = vm.activeRecipe
                r[keyPath: keyPath] = val
                vm.previewRecipe(r)
            }
        )
        return VStack(spacing: 1) {
            HStack {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                    .onTapGesture(count: 2) {
                        binding.wrappedValue = 0
                        vm.commitRecipeAction(label: "Reset \(label)", detail: "0.00", actionKind: .toneCurve)
                    }
                Spacer()
                Text(String(format: "%.2f", binding.wrappedValue)).font(.caption2.monospaced())
            }
            Slider(
                value: binding,
                in: range,
                onEditingChanged: { editing in
                    if !editing {
                        vm.commitRecipeAction(label: label, detail: String(format: "%.2f", binding.wrappedValue), actionKind: .toneCurve)
                    }
                }
            )
            .controlSize(.mini)
        }
    }

    private var currentPoints: [CurvePoint] {
        switch channel {
        case .rgb: return vm.activeRecipe.toneCurve.rgbPoints
        case .red: return vm.activeRecipe.toneCurve.redPoints
        case .green: return vm.activeRecipe.toneCurve.greenPoints
        case .blue: return vm.activeRecipe.toneCurve.bluePoints
        }
    }

    private func setPoints(_ pts: [CurvePoint], recordHistory: Bool) {
        var r = vm.activeRecipe
        switch channel {
        case .rgb: r.toneCurve.rgbPoints = pts
        case .red: r.toneCurve.redPoints = pts
        case .green: r.toneCurve.greenPoints = pts
        case .blue: r.toneCurve.bluePoints = pts
        }
        if recordHistory {
            vm.updateRecipe(r, label: "Tone Curve \(channel.rawValue)", detail: "\(pts.count) pts", actionKind: .toneCurve, recordHistoryNow: true)
        } else {
            vm.previewRecipe(r)
        }
    }

    private func resetCurrentChannel() {
        setPoints(ToneCurveSettings.linearPoints, recordHistory: true)
    }

    private func drawGrid(ctx: GraphicsContext, size: CGSize) {
        var grid = Path()
        for i in 1...3 {
            let x = size.width * CGFloat(i) / 4.0
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: size.height))
            let y = size.height * CGFloat(i) / 4.0
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.10)), lineWidth: 0.75)
        var diag = Path()
        diag.move(to: CGPoint(x: 0, y: size.height))
        diag.addLine(to: CGPoint(x: size.width, y: 0))
        ctx.stroke(diag, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 3]))
    }

    private func drawHistogramBackdrop(ctx: GraphicsContext, size: CGSize) {
        let bins = vm.histogram.luminance
        let maxVal = max(bins.max() ?? 1, 1)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: size.height))
        for (i, v) in bins.enumerated() {
            let x = CGFloat(i) / 255.0 * size.width
            let y = size.height - (CGFloat(v) / CGFloat(maxVal)) * size.height * 0.85
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: size.width, y: size.height))
        p.closeSubpath()
        ctx.fill(p, with: .color(.white.opacity(0.08)))
    }

    private func drawCurve(ctx: GraphicsContext, size: CGSize, lut: [Double]) {
        var p = Path()
        for (i, y) in lut.enumerated() {
            let xPos = CGFloat(i) / CGFloat(max(lut.count - 1, 1)) * size.width
            let yPos = (1.0 - CGFloat(y)) * size.height
            if i == 0 { p.move(to: CGPoint(x: xPos, y: yPos)) } else { p.addLine(to: CGPoint(x: xPos, y: yPos)) }
        }
        ctx.stroke(p, with: .color(channel.color), lineWidth: 1.8)
    }
}
