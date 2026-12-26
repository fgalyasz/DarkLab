import DarkLabCore
import SwiftUI

public struct InspectorView: View {
    @Bindable var vm: StudioViewModel
    @State private var selectedHSLBand: HSLColorBand = .orange
    @State private var newPresetName = ""
    @State private var newSnapshotName = ""

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                aiQuickCard
                presetsCard
                straightenCard
                geometryCard
                portraitDepthCard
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

    private var straightenCard: some View {
        card("Straighten", section: .straighten, mlAction: { Task { await vm.runAutoStraighten() } }) {
            HStack(spacing: 4) {
                Toggle(isOn: $vm.isStraightenMode) {
                    Label("Level Tool", systemImage: "level")
                }
                .toggleStyle(.button)
                .controlSize(.small)
                Button("-0.5°") { vm.nudgeStraighten(by: -0.5) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("+0.5°") { vm.nudgeStraighten(by: 0.5) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Spacer()
                Button("Reset") { vm.resetStraighten() }
                    .controlSize(.small)
            }
            straightenSliderRow
        }
    }

    private var straightenSliderRow: some View {
        VStack(spacing: 2) {
            HStack {
                Text("Angle")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("Double-click to reset")
                    .onTapGesture(count: 2) { vm.resetStraighten() }
                Spacer()
                Text(String(format: "%+.1f°", vm.activeRecipe.geometry.straightenAngle))
                    .font(.caption2.monospaced())
            }
            Slider(
                value: Binding(
                    get: { vm.activeRecipe.geometry.straightenAngle },
                    set: { vm.setStraightenAngle($0, commit: false) }
                ),
                in: StraightenMath.angleRange,
                onEditingChanged: { editing in
                    vm.isAdjustingStraightenSlider = editing
                    if !editing {
                        vm.commitRecipeAction(
                            label: "Straighten",
                            detail: String(format: "%+.1f°", vm.activeRecipe.geometry.straightenAngle),
                            actionKind: .straighten
                        )
                    }
                }
            )
            .controlSize(.mini)
        }
    }

    private var geometryCard: some View {
        card("Crop & Geometry", section: .geometry) {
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
            sliderRow("Vertical Persp", value: binding(\.geometry.verticalPerspective), range: -1...1, defaultVal: 0, actionKind: .geometry)
            sliderRow("Horizontal Persp", value: binding(\.geometry.horizontalPerspective), range: -1...1, defaultVal: 0, actionKind: .geometry)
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

    private var portraitDepthCard: some View {
        card("Portrait Depth", section: .portraitDepth) {
            HStack {
                Text("Focus Depth")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "f/%.1f", vm.activeRecipe.portraitDepth.aperture))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            sliderRow("Aperture (f-stop)", value: binding(\.portraitDepth.aperture), range: 1.4...16.0, defaultVal: 2.8, format: "f/%.1f", actionKind: .portraitDepth, commitLabel: "Portrait Aperture")
            HStack(spacing: 6) {
                Toggle(isOn: $vm.isPickingPortraitFocus) {
                    Label("Set Focus", systemImage: "scope")
                }
                .toggleStyle(.button)
                .controlSize(.small)
                Button("Center") {
                    vm.setPortraitFocusPoint(CGPoint(x: 0.5, y: 0.5), recordHistoryNow: true)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer()
                Text(String(format: "%.0f%%, %.0f%%", vm.activeRecipe.portraitDepth.focusPointX * 100, vm.activeRecipe.portraitDepth.focusPointY * 100))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }
            Text(vm.activeDepthDisparityCI != nil ? "Using embedded iPhone depth map" : "Using synthetic optical falloff")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var whiteBalanceCard: some View {
        card("White Balance", section: .whiteBalance, mlAction: { Task { await vm.runAIWhiteBalanceOnSelection() } }) {
            HStack {
                Toggle(isOn: $vm.isEyedropperActive) {
                    Label("WB Eyedropper", systemImage: "eyedropper")
                }
                .toggleStyle(.button)
                .controlSize(.small)
                Spacer()
            }
            sliderRow("Temp", value: binding(\.wb.temp), range: 3000...8500, defaultVal: 5500, format: "%.0f K", actionKind: .whiteBalance, commitLabel: "WB Temp")
            sliderRow("Tint", value: binding(\.wb.tint), range: -60...60, defaultVal: 0, format: "%.0f", actionKind: .whiteBalance, commitLabel: "WB Tint")
        }
    }

    private var basicToneCard: some View {
        card("Basic Tone", section: .tone, mlAction: { Task { await vm.runAIBasicToneOnSelection() } }) {
            sliderRow("Exposure", value: binding(\.tone.exposure), range: -2.5...2.5, defaultVal: 0, actionKind: .tone)
            sliderRow("Contrast", value: binding(\.tone.contrast), range: -1...1, defaultVal: 0, actionKind: .tone)
            sliderRow("Highlights", value: binding(\.tone.highlights), range: -1...1, defaultVal: 0, actionKind: .tone)
            sliderRow("Shadows", value: binding(\.tone.shadows), range: -1...1, defaultVal: 0, actionKind: .tone)
            sliderRow("Whites", value: binding(\.tone.whites), range: -1...1, defaultVal: 0, actionKind: .tone)
            sliderRow("Blacks", value: binding(\.tone.blacks), range: -1...1, defaultVal: 0, actionKind: .tone)
        }
    }

    private var presenceCard: some View {
        card("Presence", section: .presence) {
            sliderRow("Texture", value: binding(\.presence.texture), range: -1...1, defaultVal: 0, actionKind: .presence)
            sliderRow("Clarity", value: binding(\.presence.clarity), range: -1...1, defaultVal: 0, actionKind: .presence)
            sliderRow("Dehaze", value: binding(\.presence.dehaze), range: -1...1, defaultVal: 0, actionKind: .presence)
            sliderRow("Vibrance", value: binding(\.presence.vibrance), range: -1...1, defaultVal: 0, actionKind: .presence)
            sliderRow("Saturation", value: binding(\.presence.saturation), range: -1...1, defaultVal: 0, actionKind: .presence)
        }
    }

    private var toneCurveCard: some View {
        card("Tone Curve", section: .toneCurve) {
            ToneCurveEditorView(vm: vm)
        }
    }

    private var hslCard: some View {
        card("8-Band HSL Mixer", section: .hsl) {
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
            sliderRow("Hue", value: hslBinding(\.hue), range: -1...1, defaultVal: 0, actionKind: .hsl, commitLabel: "HSL \(selectedHSLBand.label) Hue")
            sliderRow("Saturation", value: hslBinding(\.saturation), range: -1...1, defaultVal: 0, actionKind: .hsl, commitLabel: "HSL \(selectedHSLBand.label) Sat")
            sliderRow("Luminance", value: hslBinding(\.luminance), range: -1...1, defaultVal: 0, actionKind: .hsl, commitLabel: "HSL \(selectedHSLBand.label) Lum")
        }
    }

    private var colorGradingCard: some View {
        card("Color Grading", section: .colorGrading) {
            ColorGradingCardView(vm: vm)
        }
    }

    private var filmGrainCard: some View {
        card("Organic Film Grain", section: .filmGrain) {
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
            sliderRow("Amount", value: binding(\.filmGrain.amount), range: 0...1, defaultVal: 0, actionKind: .filmGrain, commitLabel: "Grain Amount")
            sliderRow("Size", value: binding(\.filmGrain.size), range: 0...1, defaultVal: 0.35, actionKind: .filmGrain, commitLabel: "Grain Size")
            sliderRow("Roughness", value: binding(\.filmGrain.roughness), range: 0...1, defaultVal: 0.45, actionKind: .filmGrain, commitLabel: "Grain Roughness")
            sliderRow("Chromaticity", value: binding(\.filmGrain.chromaticity), range: 0...1, defaultVal: 0.15, actionKind: .filmGrain, commitLabel: "Grain Chroma")
            sliderRow("Shadow Weight", value: binding(\.filmGrain.shadowWeight), range: 0...1, defaultVal: 0.65, actionKind: .filmGrain, commitLabel: "Grain Shadows")
            sliderRow("Midtone Weight", value: binding(\.filmGrain.midtoneWeight), range: 0...1, defaultVal: 1.0, actionKind: .filmGrain, commitLabel: "Grain Midtones")
            sliderRow("Highlight Weight", value: binding(\.filmGrain.highlightWeight), range: 0...1, defaultVal: 0.25, actionKind: .filmGrain, commitLabel: "Grain Highlights")
        }
    }

    private var masksCard: some View {
        card("Local & Semantic Masks", section: .masks) {
            HStack(spacing: 4) {
                Button("+ Subj") { vm.addMask(.subject, name: "AI Subject") }
                Button("+ Sky") { vm.addMask(.sky, name: "AI Sky") }
                Button("+ Bg") { vm.addMask(.background, name: "Background") }
                Button("+ Skin") { vm.addMask(.skin, name: "Skin") }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)

            HStack(spacing: 4) {
                Button("+ Radial") { vm.addMask(.radialGradient, name: "Radial") }
                Button("+ Linear") { vm.addMask(.linearGradient, name: "Linear") }
                Button("+ Brush") { vm.addMask(.brush, name: "Brush") }
                Spacer()
                Toggle("Overlay", isOn: $vm.showMaskOverlay)
                    .toggleStyle(.button)
                    .controlSize(.mini)
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)

            ForEach(vm.activeRecipe.masks) { m in
                let isSelected = (vm.selectedMaskId ?? vm.activeRecipe.masks.first?.id) == m.id
                HStack(spacing: 4) {
                    Button {
                        vm.selectedMaskId = m.id
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.caption2)
                            Text(m.name).font(.caption).lineLimit(1)
                        }
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                    Button { vm.toggleMaskInvert(id: m.id) } label: {
                        Image(systemName: m.inverted ? "circle.lefthalf.filled" : "circle.righthalf.filled")
                            .font(.caption2)
                    }
                    .buttonStyle(.borderless)
                    .help("Invert Mask")
                    Button { vm.removeMask(id: m.id) } label: {
                        Image(systemName: "trash").font(.caption2)
                    }
                    .buttonStyle(.borderless)
                }
            }

            if let sel = activeSelectedMask {
                selectedMaskControls(sel)
            }
        }
    }

    private var activeSelectedMask: LocalMask? {
        let id = vm.selectedMaskId ?? vm.activeRecipe.masks.first?.id
        return vm.activeRecipe.masks.first(where: { $0.id == id })
    }

    @ViewBuilder
    private func selectedMaskControls(_ m: LocalMask) -> some View {
        Divider()
        if m.kind == .brush {
            HStack(spacing: 6) {
                Toggle("Erase", isOn: $vm.brushErase)
                    .toggleStyle(.button)
                    .controlSize(.mini)
                sliderRow("Brush Size", value: $vm.brushRadius, range: 0.02...0.20, defaultVal: 0.06)
            }
        } else if m.kind == .radialGradient {
            sliderRow("Feather", value: maskBinding(m.id, \.feather), range: 0.05...0.95, defaultVal: 0.5, actionKind: .mask, commitLabel: "Mask Feather")
        }
        sliderRow("Opacity", value: maskBinding(m.id, \.opacity), range: 0...1, defaultVal: 1.0, actionKind: .mask, commitLabel: "Mask Opacity")
        sliderRow("Exposure", value: maskBinding(m.id, \.exposure), range: -2...2, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Exposure")
        sliderRow("Contrast", value: maskBinding(m.id, \.contrast), range: -1...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Contrast")
        sliderRow("Highlights", value: maskBinding(m.id, \.highlights), range: -1...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Highlights")
        sliderRow("Shadows", value: maskBinding(m.id, \.shadows), range: -1...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Shadows")
        sliderRow("Temp", value: maskBinding(m.id, \.temp), range: -2000...2000, defaultVal: 0, format: "%.0f", actionKind: .mask, commitLabel: "Mask Temp")
        sliderRow("Tint", value: maskBinding(m.id, \.tint), range: -50...50, defaultVal: 0, format: "%.0f", actionKind: .mask, commitLabel: "Mask Tint")
        sliderRow("Saturation", value: maskBinding(m.id, \.saturation), range: -1...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Saturation")
        sliderRow("Clarity", value: maskBinding(m.id, \.clarity), range: 0...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Clarity")
        sliderRow("Dehaze", value: maskBinding(m.id, \.dehaze), range: -1...1, defaultVal: 0, actionKind: .mask, commitLabel: "Mask Dehaze")
    }

    private func maskBinding(
        _ id: UUID,
        _ keyPath: WritableKeyPath<LocalMask, Double>
    ) -> Binding<Double> {
        Binding(
            get: { vm.activeRecipe.masks.first(where: { $0.id == id })?[keyPath: keyPath] ?? 0 },
            set: { val in
                var r = vm.activeRecipe
                guard let idx = r.masks.firstIndex(where: { $0.id == id }) else { return }
                r.masks[idx][keyPath: keyPath] = val
                vm.previewRecipe(r)
            }
        )
    }

    private var detailCard: some View {
        card("Detail & De-Smartphone", section: .detail) {
            sliderRow("Sharpening", value: binding(\.detail.sharpening), range: 0...1, defaultVal: 0, actionKind: .detail)
            sliderRow("Luminance NR", value: binding(\.detail.luminanceNR), range: 0...1, defaultVal: 0, actionKind: .detail)
            sliderRow("Color NR", value: binding(\.detail.colorNR), range: 0...1, defaultVal: 0, actionKind: .detail)
            sliderRow("Halo Cleanup", value: binding(\.detail.deSmartphoneHalo), range: 0...1, defaultVal: 0, actionKind: .detail)
        }
    }

    private var vignetteCard: some View {
        card("Vignette", section: .vignette) {
            sliderRow("Amount", value: binding(\.vignette.amount), range: -1...1, defaultVal: 0, actionKind: .vignette, commitLabel: "Vignette")
            sliderRow("Feather", value: binding(\.vignette.feather), range: 0...1, defaultVal: 0.5, actionKind: .vignette, commitLabel: "Vignette Feather")
        }
    }

    private var presetsCard: some View {
        card("Presets", section: .presets) {
            HStack(spacing: 4) {
                TextField("New preset name…", text: $newPresetName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                Button("Save") {
                    vm.saveCurrentAsPreset(name: newPresetName)
                    newPresetName = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(newPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(vm.userPresets) { preset in
                        let selected = vm.activePresetId == preset.id
                        HStack(spacing: 2) {
                            Button(preset.name) { vm.applyPreset(preset) }
                                .buttonStyle(.bordered)
                                .tint(selected ? Color.accentColor : nil)
                            if !preset.isBuiltIn {
                                Button { vm.deletePreset(id: preset.id) } label: {
                                    Image(systemName: "xmark").font(.caption2)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
            .controlSize(.mini)
            if vm.activePresetId != nil {
                VStack(spacing: 2) {
                    HStack {
                        Text("Amount").font(.caption2).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.2f", vm.presetAmount)).font(.caption2.monospaced())
                    }
                    Slider(
                        value: Binding(get: { vm.presetAmount }, set: { vm.updatePresetAmount($0) }),
                        in: 0...1,
                        onEditingChanged: { editing in
                            if !editing { vm.commitPresetAmount() }
                        }
                    )
                    .controlSize(.mini)
                }
            }
        }
    }

    private var historyCard: some View {
        card("Actions, Snapshots & History") {
            HStack(spacing: 4) {
                Button("Copy") { vm.copyActiveRecipe() }
                Button("Paste") { vm.pasteToSelection() }
                Button("Paste…") { vm.showSelectivePasteSheet = true }
                    .disabled(vm.clipboardRecipe == nil)
                Toggle("Sync", isOn: $vm.autoSyncEnabled)
                    .toggleStyle(.checkbox)
            }
            .controlSize(.mini)
            HStack(spacing: 4) {
                Button { vm.undo() } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(!vm.canUndo)
                Button { vm.redo() } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward")
                }
                .disabled(!vm.canRedo)
                Button("Reset") { vm.resetActiveRecipe() }
                Toggle("Panel", isOn: $vm.showHistoryPanel)
                    .toggleStyle(.button)
            }
            .controlSize(.mini)
            Divider()
            HStack(spacing: 4) {
                TextField("Snapshot…", text: $newSnapshotName)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.mini)
                Button("+ Snap") {
                    vm.createSnapshot(name: newSnapshotName)
                    newSnapshotName = ""
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            if let snaps = vm.activeAssetId.flatMap({ vm.snapshotsByAssetId[$0] }), !snaps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(snaps) { snap in
                            HStack(spacing: 2) {
                                Button(snap.name) { vm.restoreSnapshot(snap) }
                                    .buttonStyle(.bordered)
                                Button { vm.deleteSnapshot(id: snap.id) } label: {
                                    Image(systemName: "xmark").font(.caption2)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
                .controlSize(.mini)
            }
        }
    }

    private func sectionToggleBinding(_ section: DevelopSection) -> Binding<Bool> {
        Binding(
            get: { vm.activeRecipe.isSectionEnabled(section) },
            set: { enabled in vm.setSectionEnabled(section, enabled) }
        )
    }

    private func card<Content: View>(
        _ title: String,
        section: DevelopSection? = nil,
        mlAction: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isEnabled = section.map { vm.activeRecipe.isSectionEnabled($0) } ?? true
        return GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                content()
            }
            .opacity(isEnabled ? 1.0 : 0.42)
            .disabled(!isEnabled)
        } label: {
            HStack(spacing: 6) {
                if let section {
                    Toggle("", isOn: sectionToggleBinding(section))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(isEnabled ? .primary : .secondary)
                    .lineLimit(1)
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
        format: String = "%.2f",
        actionKind: EditActionKind = .adjustment,
        commitLabel: String? = nil
    ) -> some View {
        let label = commitLabel ?? title
        return VStack(spacing: 2) {
            HStack {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .help("Double-click to reset")
                    .onTapGesture(count: 2) {
                        value.wrappedValue = defaultVal
                        vm.commitRecipeAction(label: "Reset \(label)", detail: String(format: format, defaultVal), actionKind: actionKind)
                    }
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption2.monospaced())
            }
            Slider(
                value: value,
                in: range,
                onEditingChanged: { editing in
                    if !editing {
                        vm.commitRecipeAction(label: label, detail: String(format: format, value.wrappedValue), actionKind: actionKind)
                    }
                }
            )
            .controlSize(.mini)
        }
    }

    private func binding(_ keyPath: WritableKeyPath<EditRecipe, Double>) -> Binding<Double> {
        Binding(
            get: { vm.activeRecipe[keyPath: keyPath] },
            set: { newVal in
                var r = vm.activeRecipe
                r[keyPath: keyPath] = newVal
                vm.previewRecipe(r)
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

    private func setHSLBand(_ band: HSLColorBand, _ value: HSLBand, recordHistory: Bool = true) {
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
        if recordHistory {
            vm.updateRecipe(r, label: "Reset HSL \(band.label)", actionKind: .hsl, recordHistoryNow: true)
        } else {
            vm.previewRecipe(r)
        }
    }

    private func hslBinding(_ keyPath: WritableKeyPath<HSLBand, Double>) -> Binding<Double> {
        Binding(
            get: { hslBandValue(selectedHSLBand)[keyPath: keyPath] },
            set: { newVal in
                var band = hslBandValue(selectedHSLBand)
                band[keyPath: keyPath] = newVal
                setHSLBand(selectedHSLBand, band, recordHistory: false)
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
