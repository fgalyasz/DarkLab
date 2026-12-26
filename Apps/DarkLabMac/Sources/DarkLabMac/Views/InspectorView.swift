import DarkLabCore
import SwiftUI

public struct InspectorView: View {
    @Bindable var vm: StudioViewModel
    @State private var selectedHSLBand: HSLColorBand = .orange

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                aiQuickCard
                geometryCard
                whiteBalanceCard
                basicToneCard
                presenceCard
                toneCurveCard
                hslCard
                colorGradingCard
                filmGrainCard
                masksCard
                detailCard
                vignetteCard
                historyCard
            }
            .frame(width: 282, alignment: .leading)
            .padding(12)
        }
        .frame(width: 310)
        .clipped()
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
    }

    private var aiQuickCard: some View {
        GroupBox {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Button("AI Auto-Develop") { Task { await vm.runAIAutoDevelopOnSelection() } }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.83, green: 0.64, blue: 0.35))
                    Button("Smart Crop") { vm.showBatchCropSheet = true }
                        .buttonStyle(.bordered)
                }
                HStack(spacing: 6) {
                    Button("Tone Match") { vm.showToneMatchSheet = true }
                    Button("Style Match") { vm.showStyleMatchSheet = true }
                    Button("A4/A3 Print") { vm.showPrintExportSheet = true }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        } label: {
            Label("AI Magic Studio", systemImage: "wand.and.stars")
                .font(.caption.bold())
        }
    }

    private var geometryCard: some View {
        card("Crop & Geometry") {
            HStack(spacing: 6) {
                Toggle("Crop Tool", isOn: $vm.isCropMode)
                    .toggleStyle(.button)
                    .controlSize(.small)
                Picker("Aspect", selection: Binding(
                    get: { vm.activeRecipe.geometry.aspectRatioPreset },
                    set: { preset in
                        var r = vm.activeRecipe
                        r.geometry.aspectRatioPreset = preset
                        vm.updateRecipe(r, label: "Aspect \(preset.rawValue)", recordHistoryNow: true)
                    }
                )) {
                    ForEach(AspectRatioPreset.allCases, id: \.self) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                Spacer()
                Button("Reset") { vm.resetGeometry() }
                    .controlSize(.small)
            }
            sliderRow("Straighten", value: binding(\.geometry.straightenAngle), range: -45...45, defaultVal: 0, format: "%.1f°")
            sliderRow("Vertical Persp", value: binding(\.geometry.verticalPerspective), range: -1...1, defaultVal: 0)
            sliderRow("Horizontal Persp", value: binding(\.geometry.horizontalPerspective), range: -1...1, defaultVal: 0)
            HStack(spacing: 6) {
                Button { vm.rotate90(clockwise: false) } label: { Image(systemName: "rotate.left") }
                Button { vm.rotate90(clockwise: true) } label: { Image(systemName: "rotate.right") }
                Button { vm.flipHorizontal() } label: { Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
                Button { vm.flipVertical() } label: { Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down") }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var whiteBalanceCard: some View {
        card("White Balance", mlAction: { Task { await vm.runAIAutoDevelopOnSelection() } }) {
            HStack {
                Toggle(isOn: $vm.isEyedropperActive) {
                    Label("WB Eyedropper", systemImage: "eyedropper")
                }
                .toggleStyle(.button)
                .controlSize(.small)
                Spacer()
            }
            sliderRow("Temp", value: binding(\.wb.temp), range: 3000...8500, defaultVal: 5500, format: "%.0f K")
            sliderRow("Tint", value: binding(\.wb.tint), range: -60...60, defaultVal: 0, format: "%.0f")
        }
    }

    private var basicToneCard: some View {
        card("Basic Tone", mlAction: { Task { await vm.runAIAutoDevelopOnSelection() } }) {
            sliderRow("Exposure", value: binding(\.tone.exposure), range: -2.5...2.5, defaultVal: 0)
            sliderRow("Contrast", value: binding(\.tone.contrast), range: -1...1, defaultVal: 0)
            sliderRow("Highlights", value: binding(\.tone.highlights), range: -1...1, defaultVal: 0)
            sliderRow("Shadows", value: binding(\.tone.shadows), range: -1...1, defaultVal: 0)
            sliderRow("Whites", value: binding(\.tone.whites), range: -1...1, defaultVal: 0)
            sliderRow("Blacks", value: binding(\.tone.blacks), range: -1...1, defaultVal: 0)
        }
    }

    private var presenceCard: some View {
        card("Presence") {
            sliderRow("Texture", value: binding(\.presence.texture), range: -1...1, defaultVal: 0)
            sliderRow("Clarity", value: binding(\.presence.clarity), range: -1...1, defaultVal: 0)
            sliderRow("Dehaze", value: binding(\.presence.dehaze), range: -1...1, defaultVal: 0)
            sliderRow("Vibrance", value: binding(\.presence.vibrance), range: -1...1, defaultVal: 0)
            sliderRow("Saturation", value: binding(\.presence.saturation), range: -1...1, defaultVal: 0)
        }
    }

    private var toneCurveCard: some View {
        card("Tone Curve") {
            ToneCurveEditorView(vm: vm)
        }
    }

    private var hslCard: some View {
        card("8-Band HSL Mixer") {
            HStack(spacing: 6) {
                ForEach(HSLColorBand.allCases, id: \.self) { band in
                    let active = band == selectedHSLBand
                    let current = hslBandValue(band)
                    let edited = abs(current.hue) > 0.001 || abs(current.saturation) > 0.001 || abs(current.luminance) > 0.001
                    Button {
                        selectedHSLBand = band
                    } label: {
                        Circle()
                            .fill(band.swatchColor)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().stroke(active ? Color.white : Color.clear, lineWidth: 2))
                            .overlay(alignment: .bottomTrailing) {
                                if edited {
                                    Circle().fill(Color.white).frame(width: 5, height: 5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .help(band.label)
                }
            }
            HStack {
                Text(selectedHSLBand.label).font(.caption2.bold())
                Spacer()
                Button("Reset Band") { setHSLBand(selectedHSLBand, HSLBand()) }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                Button("Reset All") {
                    var r = vm.activeRecipe
                    r.hsl = HSLSettings()
                    vm.updateRecipe(r, label: "Reset HSL", recordHistoryNow: true)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            sliderRow("Hue", value: hslBinding(\.hue), range: -1...1, defaultVal: 0)
            sliderRow("Saturation", value: hslBinding(\.saturation), range: -1...1, defaultVal: 0)
            sliderRow("Luminance", value: hslBinding(\.luminance), range: -1...1, defaultVal: 0)
        }
    }

    private var colorGradingCard: some View {
        card("Color Grading") {
            ColorGradingCardView(vm: vm)
        }
    }

    private var filmGrainCard: some View {
        card("Organic Film Grain") {
            HStack(spacing: 4) {
                ForEach(FilmGrainPreset.builtIn) { preset in
                    Button(preset.name.components(separatedBy: " ").first ?? preset.name) {
                        var r = vm.activeRecipe
                        r.filmGrain = preset.settings
                        vm.updateRecipe(r, label: "Grain: \(preset.name)", recordHistoryNow: true)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            sliderRow("Amount", value: binding(\.filmGrain.amount), range: 0...1, defaultVal: 0)
            sliderRow("Size", value: binding(\.filmGrain.size), range: 0...1, defaultVal: 0.35)
            sliderRow("Roughness", value: binding(\.filmGrain.roughness), range: 0...1, defaultVal: 0.45)
            sliderRow("Chromaticity", value: binding(\.filmGrain.chromaticity), range: 0...1, defaultVal: 0.15)
        }
    }

    private var masksCard: some View {
        card("Local & Semantic Masks") {
            HStack {
                Button("+ Subject") { vm.addMask(.subject, name: "AI Subject") }
                Button("+ Sky") { vm.addMask(.sky, name: "AI Sky") }
                Button("+ Radial") { vm.addMask(.radialGradient, name: "Radial") }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            ForEach(vm.activeRecipe.masks) { m in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(m.name).font(.caption)
                        Spacer()
                        Text(String(format: "%+.1f EV", m.exposure)).font(.caption.monospaced())
                        Button { vm.removeMask(id: m.id) } label: {
                            Image(systemName: "trash").font(.caption2)
                        }
                        .buttonStyle(.borderless)
                    }
                    Slider(
                        value: Binding(
                            get: { m.exposure },
                            set: { vm.updateMaskExposure(id: m.id, exposure: $0) }
                        ),
                        in: -2.0...2.0
                    )
                    .controlSize(.mini)
                }
            }
        }
    }

    private var detailCard: some View {
        card("Detail & De-Smartphone") {
            sliderRow("Sharpening", value: binding(\.detail.sharpening), range: 0...1, defaultVal: 0)
            sliderRow("Luminance NR", value: binding(\.detail.luminanceNR), range: 0...1, defaultVal: 0)
            sliderRow("Halo Cleanup", value: binding(\.detail.deSmartphoneHalo), range: 0...1, defaultVal: 0)
        }
    }

    private var vignetteCard: some View {
        card("Vignette") {
            sliderRow("Amount", value: binding(\.vignette.amount), range: -1...1, defaultVal: 0)
            sliderRow("Feather", value: binding(\.vignette.feather), range: 0...1, defaultVal: 0.5)
        }
    }

    private var historyCard: some View {
        card("Actions & History") {
            HStack {
                Button("Copy") { vm.copyActiveRecipe() }
                Button("Paste") { vm.pasteToSelection() }
                Toggle("Auto-Sync", isOn: $vm.autoSyncEnabled)
                    .toggleStyle(.checkbox)
            }
            .controlSize(.small)
            HStack {
                Button("Undo") { vm.undo() }
                Button("Redo") { vm.redo() }
                Button("Reset") { vm.resetActiveRecipe() }
            }
            .controlSize(.small)
        }
    }

    private func card<Content: View>(
        _ title: String,
        mlAction: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                content()
            }
        } label: {
            HStack {
                Text(title).font(.caption.bold())
                Spacer()
                if let mlAction {
                    Button("AI") { mlAction() }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }
            }
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        defaultVal: Double,
        format: String = "%.2f"
    ) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("Double-click to reset")
                    .onTapGesture(count: 2) { value.wrappedValue = defaultVal }
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption2.monospaced())
            }
            Slider(value: value, in: range)
                .controlSize(.mini)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<EditRecipe, Double>) -> Binding<Double> {
        Binding(
            get: { vm.activeRecipe[keyPath: keyPath] },
            set: { newVal in
                var r = vm.activeRecipe
                r[keyPath: keyPath] = newVal
                vm.updateRecipe(r)
            }
        )
    }

    private func hslBandValue(_ band: HSLColorBand) -> HSLBand {
        switch band {
        case .red: return vm.activeRecipe.hsl.red
        case .orange: return vm.activeRecipe.hsl.orange
        case .yellow: return vm.activeRecipe.hsl.yellow
        case .green: return vm.activeRecipe.hsl.green
        case .aqua: return vm.activeRecipe.hsl.aqua
        case .blue: return vm.activeRecipe.hsl.blue
        case .purple: return vm.activeRecipe.hsl.purple
        case .magenta: return vm.activeRecipe.hsl.magenta
        }
    }

    private func setHSLBand(_ band: HSLColorBand, _ value: HSLBand) {
        var r = vm.activeRecipe
        switch band {
        case .red: r.hsl.red = value
        case .orange: r.hsl.orange = value
        case .yellow: r.hsl.yellow = value
        case .green: r.hsl.green = value
        case .aqua: r.hsl.aqua = value
        case .blue: r.hsl.blue = value
        case .purple: r.hsl.purple = value
        case .magenta: r.hsl.magenta = value
        }
        vm.updateRecipe(r, label: "HSL \(band.label)")
    }

    private func hslBinding(_ keyPath: WritableKeyPath<HSLBand, Double>) -> Binding<Double> {
        Binding(
            get: { hslBandValue(selectedHSLBand)[keyPath: keyPath] },
            set: { newVal in
                var band = hslBandValue(selectedHSLBand)
                band[keyPath: keyPath] = newVal
                setHSLBand(selectedHSLBand, band)
            }
        )
    }
}

private enum HSLColorBand: CaseIterable {
    case red, orange, yellow, green, aqua, blue, purple, magenta

    var label: String {
        switch self {
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .aqua: return "Aqua"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .magenta: return "Magenta"
        }
    }

    var swatchColor: Color {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .aqua: return .cyan
        case .blue: return .blue
        case .purple: return .purple
        case .magenta: return .pink
        }
    }
}
