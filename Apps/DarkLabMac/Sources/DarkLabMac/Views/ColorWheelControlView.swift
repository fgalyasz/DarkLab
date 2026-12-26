import DarkLabCore
import SwiftUI

public enum ColorWheelRole: String, CaseIterable, Sendable {
    case shadows = "Shad"
    case midtones = "Mid"
    case highlights = "High"
    case global = "Global"
}

public struct ColorWheelControlView: View {
    @Binding public var wheel: ColorWheel
    public let size: CGFloat
    public let onCommit: () -> Void

    public init(wheel: Binding<ColorWheel>, size: CGFloat = 132, onCommit: @escaping () -> Void = {}) {
        self._wheel = wheel
        self.size = size
        self.onCommit = onCommit
    }

    public var body: some View {
        let radius = size * 0.5
        let maxR = Double(radius - 7)
        let offset = ColorWheelMath.puckOffset(hue: wheel.hue, saturation: wheel.saturation, maxRadius: maxR)
        let puckX = radius + CGFloat(offset.dx)
        let puckY = radius + CGFloat(offset.dy)

        ZStack {
            Circle()
                .fill(AngularGradient(
                    colors: [.red, .yellow, .green, .cyan, .blue, Color(red: 1, green: 0, blue: 1), .red],
                    center: .center
                ))
                .overlay(
                    Circle().fill(RadialGradient(
                        colors: [.white.opacity(0.88), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: radius
                    ))
                )
                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 1))

            Path { p in
                p.move(to: CGPoint(x: radius - 5, y: radius))
                p.addLine(to: CGPoint(x: radius + 5, y: radius))
                p.move(to: CGPoint(x: radius, y: radius - 5))
                p.addLine(to: CGPoint(x: radius, y: radius + 5))
            }
            .stroke(Color.black.opacity(0.45), lineWidth: 1)

            Circle()
                .fill(Color.white)
                .frame(width: 11, height: 11)
                .overlay(Circle().stroke(Color.black.opacity(0.7), lineWidth: 1.5))
                .position(x: puckX, y: puckY)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let hs = ColorWheelMath.hueSaturation(
                        dx: Double(value.location.x - radius),
                        dy: Double(value.location.y - radius),
                        maxRadius: maxR
                    )
                    wheel.hue = hs.hue
                    wheel.saturation = hs.saturation
                }
                .onEnded { _ in
                    onCommit()
                }
        )
        .onTapGesture(count: 2) {
            wheel.hue = 0
            wheel.saturation = 0
            onCommit()
        }
    }
}

public struct ColorGradingCardView: View {
    @Bindable var vm: StudioViewModel
    @State private var role: ColorWheelRole = .shadows

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Wheel", selection: $role) {
                ForEach(ColorWheelRole.allCases, id: \.self) { r in
                    Text(r.rawValue).tag(r)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)

            HStack {
                Spacer()
                ColorWheelControlView(wheel: wheelBinding) {
                    let w = wheelBinding.wrappedValue
                    vm.commitRecipeAction(
                        label: "Grading \(role.rawValue)",
                        detail: String(format: "%.0f° %.0f%%", w.hue, w.saturation * 100),
                        actionKind: .colorGrading
                    )
                }
                Spacer()
            }

            HStack {
                Text(String(format: "Hue %.0f°  Sat %.0f%%", wheelBinding.wrappedValue.hue, wheelBinding.wrappedValue.saturation * 100))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset") {
                    wheelBinding.wrappedValue = ColorWheel()
                    vm.commitRecipeAction(label: "Reset Grading \(role.rawValue)", actionKind: .colorGrading)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            gradingSlider("Luminance", label: "Grading \(role.rawValue) Lum", value: Binding(
                get: { wheelBinding.wrappedValue.luminance },
                set: { val in var w = wheelBinding.wrappedValue; w.luminance = val; wheelBinding.wrappedValue = w }
            ), range: -1...1, defaultVal: 0)
            gradingSlider("Blending", label: "Grading Blending", value: recipeBinding(\.colorGrading.blending), range: 0...1, defaultVal: 0.5)
            gradingSlider("Balance", label: "Grading Balance", value: recipeBinding(\.colorGrading.balance), range: -1...1, defaultVal: 0)
        }
    }

    private var wheelBinding: Binding<ColorWheel> {
        Binding(
            get: {
                switch role {
                case .shadows: return vm.activeRecipe.colorGrading.shadows
                case .midtones: return vm.activeRecipe.colorGrading.midtones
                case .highlights: return vm.activeRecipe.colorGrading.highlights
                case .global: return vm.activeRecipe.colorGrading.global
                }
            },
            set: { newVal in
                var r = vm.activeRecipe
                switch role {
                case .shadows: r.colorGrading.shadows = newVal
                case .midtones: r.colorGrading.midtones = newVal
                case .highlights: r.colorGrading.highlights = newVal
                case .global: r.colorGrading.global = newVal
                }
                vm.previewRecipe(r)
            }
        )
    }

    private func recipeBinding(_ keyPath: WritableKeyPath<EditRecipe, Double>) -> Binding<Double> {
        Binding(
            get: { vm.activeRecipe[keyPath: keyPath] },
            set: { newVal in
                var r = vm.activeRecipe
                r[keyPath: keyPath] = newVal
                vm.previewRecipe(r)
            }
        )
    }

    private func gradingSlider(_ title: String, label: String, value: Binding<Double>, range: ClosedRange<Double>, defaultVal: Double) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title).font(.caption2).foregroundStyle(.secondary)
                    .onTapGesture(count: 2) {
                        value.wrappedValue = defaultVal
                        vm.commitRecipeAction(label: "Reset \(label)", detail: String(format: "%.2f", defaultVal), actionKind: .colorGrading)
                    }
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue)).font(.caption2.monospaced())
            }
            Slider(
                value: value,
                in: range,
                onEditingChanged: { editing in
                    if !editing {
                        vm.commitRecipeAction(label: label, detail: String(format: "%.2f", value.wrappedValue), actionKind: .colorGrading)
                    }
                }
            )
            .controlSize(.mini)
        }
    }
}
