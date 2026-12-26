import DarkLabCore
import SwiftUI

public struct InspectorView: View {
    @Bindable var vm: StudioViewModel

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
            sliderRow("Shadows Lift", value: binding(\.toneCurve.shadowsLift), range: 0...0.35, defaultVal: 0)
            sliderRow("Darks", value: binding(\.toneCurve.darks), range: -0.5...0.5, defaultVal: 0)
            sliderRow("Lights", value: binding(\.toneCurve.lights), range: -0.5...0.5, defaultVal: 0)
            sliderRow("Highlights", value: binding(\.toneCurve.highlightsLift), range: -0.35...0.35, defaultVal: 0)
        }
    }

    private var hslCard: some View {
        card("8-Band HSL (Skin & Sky)") {
            sliderRow("Orange Hue", value: binding(\.hsl.orange.hue), range: -1...1, defaultVal: 0)
            sliderRow("Orange Sat", value: binding(\.hsl.orange.saturation), range: -1...1, defaultVal: 0)
            sliderRow("Orange Lum", value: binding(\.hsl.orange.luminance), range: -1...1, defaultVal: 0)
            sliderRow("Blue Sat", value: binding(\.hsl.blue.saturation), range: -1...1, defaultVal: 0)
            sliderRow("Green Sat", value: binding(\.hsl.green.saturation), range: -1...1, defaultVal: 0)
        }
    }

    private var colorGradingCard: some View {
        card("Color Grading Wheels") {
            sliderRow("Shad Hue", value: binding(\.colorGrading.shadows.hue), range: 0...360, defaultVal: 0, format: "%.0f°")
            sliderRow("Shad Sat", value: binding(\.colorGrading.shadows.saturation), range: 0...1, defaultVal: 0)
            sliderRow("High Hue", value: binding(\.colorGrading.highlights.hue), range: 0...360, defaultVal: 0, format: "%.0f°")
            sliderRow("High Sat", value: binding(\.colorGrading.highlights.saturation), range: 0...1, defaultVal: 0)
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
}
