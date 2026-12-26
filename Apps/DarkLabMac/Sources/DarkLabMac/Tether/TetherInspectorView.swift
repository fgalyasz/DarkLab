import DarkLabTether
import SwiftUI

public struct TetherInspectorView: View {
    @Bindable var tetherVM: TetherViewModel

    public init(tetherVM: TetherViewModel) {
        self.tetherVM = tetherVM
    }

    private var supportsProHardwareControls: Bool {
        tetherVM.sourceKind == .companion || tetherVM.sourceKind == .mockSimulator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                connectionSection
                Divider()
                portraitSection
                    .disabled(!supportsProHardwareControls)
                    .opacity(supportsProHardwareControls ? 1.0 : 0.42)
                Divider()
                lensAndFormatSection
                    .disabled(!supportsProHardwareControls)
                    .opacity(supportsProHardwareControls ? 1.0 : 0.42)
                Divider()
                exposureSection
                    .disabled(!supportsProHardwareControls)
                    .opacity(supportsProHardwareControls ? 1.0 : 0.42)
                Divider()
                focusSection
                Divider()
                whiteBalanceAndLightSection
                    .disabled(!supportsProHardwareControls)
                    .opacity(supportsProHardwareControls ? 1.0 : 0.42)
                Divider()
                captureAndSaveSection
            }
            .frame(width: 296, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .frame(width: 328)
        .clipped()
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle()
                    .fill(tetherVM.sourceKind == .disconnected ? Color.gray : Color.green)
                    .frame(width: 8, height: 8)
                Text(sourceTitle).font(.headline).lineLimit(1)
                Spacer()
                Button("Pair") { tetherVM.showPairingSheet = true }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if tetherVM.sourceKind == .continuityFallback {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Continuity Camera is preview-only. Install & pair DarkLab Tether iOS (Xcode USB) for ProRAW, Lenses, Portrait, Focus, Exposure, Flash & Blackout.")
                        .font(.caption2)
                        .foregroundStyle(Color(red: 0.95, green: 0.76, blue: 0.42))
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Try Mock Pro Camera") {
                        tetherVM.startMockProCamera()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            }
            Toggle("Blackout iPhone", isOn: Binding(
                get: { tetherVM.isBlackout },
                set: { _ in tetherVM.toggleBlackout() }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!supportsProHardwareControls)
            .opacity(supportsProHardwareControls ? 1.0 : 0.42)
        }
    }

    private var sourceTitle: String {
        switch tetherVM.sourceKind {
        case .disconnected: return "Not Connected"
        case .companion: return tetherVM.capabilities.deviceName
        case .continuityFallback: return "Continuity Camera"
        case .mockSimulator: return "Mock iPhone 16 Pro"
        }
    }

    private var portraitSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { tetherVM.settings.portrait.isEnabled },
                set: { enabled in tetherVM.updateSettings { $0.portrait.isEnabled = enabled } }
            )) {
                Label("Portrait Mode (Depth)", systemImage: "person.crop.rectangle")
                    .font(.subheadline.bold())
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(!tetherVM.capabilities.supportsPortraitDepth)

            if tetherVM.settings.portrait.isEnabled {
                HStack {
                    Text("Aperture").font(.caption)
                    Spacer()
                    Button("-") { tetherVM.stepPortraitAperture(delta: -1) }.controlSize(.mini)
                    Text(ApertureStopTable.format(tetherVM.settings.portrait.simulatedAperture))
                        .font(.caption.monospaced().bold())
                        .frame(width: 54)
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                    Button("+") { tetherVM.stepPortraitAperture(delta: 1) }.controlSize(.mini)
                }
                Text("HEIF + AVDepthData saved natively to Apple Photos.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var lensAndFormatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lens & Format").font(.subheadline.bold())
            let lenses = tetherVM.settings.portrait.isEnabled
                ? tetherVM.capabilities.lenses.filter(\.supportsDepth)
                : tetherVM.capabilities.lenses
            HStack(spacing: 6) {
                ForEach(lenses) { lens in
                    Button(lens.label) {
                        tetherVM.updateSettings { $0.lensId = lens.id }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(tetherVM.settings.lensId == lens.id ? Color(red: 0.83, green: 0.64, blue: 0.35) : .secondary)
                }
            }

            HStack {
                Text("Format").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Format", selection: Binding(
                    get: { tetherVM.settings.format },
                    set: { fmt in tetherVM.updateSettings { $0.format = fmt } }
                )) {
                    ForEach(tetherVM.capabilities.supportedFormats, id: \.self) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                Picker("MP", selection: Binding(
                    get: { tetherVM.settings.resolution },
                    set: { res in tetherVM.updateSettings { $0.resolution = res } }
                )) {
                    ForEach(tetherVM.capabilities.supportedResolutions, id: \.self) { res in
                        Text(res.label).tag(res)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }

            HStack {
                Text("Aspect").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Aspect", selection: Binding(
                    get: { tetherVM.settings.aspectRatio },
                    set: { ratio in tetherVM.updateSettings { $0.aspectRatio = ratio } }
                )) {
                    ForEach(AspectRatioOption.allCases, id: \.self) { ratio in
                        Text(ratio.rawValue).tag(ratio)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
        }
    }

    private var exposureSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Exposure (1/3 Stop)").font(.subheadline.bold())
            HStack {
                Text("Mode").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Mode", selection: Binding(
                    get: { tetherVM.settings.exposureMode },
                    set: { mode in tetherVM.updateSettings { $0.exposureMode = mode } }
                )) {
                    ForEach(ExposureMode.allCases, id: \.self) { mode in
                        Text(mode.shortCode).tag(mode)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.segmented)
                .frame(width: 210)
            }

            HStack {
                Text("EV Comp").font(.caption)
                Spacer()
                Button("-") { tetherVM.stepEV(delta: -1) }.controlSize(.mini)
                Text(EVStepTable.format(thirds: tetherVM.settings.evBiasThirds))
                    .font(.caption.monospaced().bold())
                    .frame(width: 66)
                Button("+") { tetherVM.stepEV(delta: 1) }.controlSize(.mini)
            }

            if tetherVM.settings.exposureMode == .shutterPriority || tetherVM.settings.exposureMode == .manual {
                HStack {
                    Text("Shutter").font(.caption)
                    Spacer()
                    Button("-") { tetherVM.stepShutter(delta: -1) }.controlSize(.mini)
                    Text(ShutterStopTable.format(tetherVM.settings.shutterSeconds))
                        .font(.caption.monospaced().bold())
                        .frame(width: 66)
                    Button("+") { tetherVM.stepShutter(delta: 1) }.controlSize(.mini)
                }
            }

            if tetherVM.settings.exposureMode == .shutterPriority {
                HStack {
                    Text("Auto-ISO Cap").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Picker("Auto-ISO Cap", selection: Binding(
                        get: { tetherVM.settings.autoISOCap },
                        set: { cap in tetherVM.updateSettings { $0.autoISOCap = cap } }
                    )) {
                        ForEach([400.0, 800.0, 1600.0, 3200.0], id: \.self) { cap in
                            Text("Max \(Int(cap))").tag(cap)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }
            }

            exposureMeterBar

            if tetherVM.settings.exposureMode == .isoPriority || tetherVM.settings.exposureMode == .manual {
                HStack {
                    Text("ISO").font(.caption)
                    Spacer()
                    Button("-") { tetherVM.stepISO(delta: -1) }.controlSize(.mini)
                    Text(ISOStopTable.format(tetherVM.settings.iso))
                        .font(.caption.monospaced().bold())
                        .frame(width: 66)
                    Button("+") { tetherVM.stepISO(delta: 1) }.controlSize(.mini)
                }
            }
        }
    }

    private var exposureMeterBar: some View {
        let clamped = min(max(tetherVM.telemetry.exposureOffsetEV, -3.0), 3.0)
        let norm = (clamped + 3.0) / 6.0
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("-3").font(.caption2.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Text("0").font(.caption2.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Text("+3 EV").font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12)).frame(height: 5)
                    Circle()
                        .fill(abs(clamped) > 1.3 ? Color.orange : Color(red: 0.83, green: 0.64, blue: 0.35))
                        .frame(width: 9, height: 9)
                        .offset(x: max(0, geo.size.width * norm - 4.5))
                }
            }
            .frame(height: 10)
        }
    }

    private var focusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Focus & Eye Inspection").font(.subheadline.bold())
                Spacer()
                Button("Eye AF (E)") { tetherVM.triggerEyeAF() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            HStack {
                Text("AF Mode").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("AF Mode", selection: Binding(
                    get: { tetherVM.settings.focusMode },
                    set: { mode in tetherVM.updateSettings { $0.focusMode = mode } }
                )) {
                    Text("AF-C").tag(FocusMode.continuousAF)
                    Text("AF-S").tag(FocusMode.singleAF)
                    Text("Lock").tag(FocusMode.locked)
                    Text("MF").tag(FocusMode.manual)
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.segmented)
                .frame(width: 210)
            }
            .disabled(!supportsProHardwareControls)
            .opacity(supportsProHardwareControls ? 1.0 : 0.42)

            HStack(spacing: 10) {
                Toggle("Loupe", isOn: $tetherVM.showLoupe).controlSize(.small)
                Spacer()
                Picker("", selection: $tetherVM.loupeScale) {
                    Text("2×").tag(2.0)
                    Text("4×").tag(4.0)
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.segmented)
                .frame(width: 90)
            }
            HStack(spacing: 16) {
                Toggle("Peaking", isOn: $tetherVM.focusPeaking).controlSize(.small)
                Toggle("Zebra", isOn: $tetherVM.zebraHighlights).controlSize(.small)
                Spacer()
            }
            HStack {
                Text("Grid").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Grid", selection: $tetherVM.gridKind) {
                    ForEach(TetherGridKind.allCases, id: \.self) { g in
                        Text(g.rawValue).tag(g)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }
            HStack {
                Text("MF").font(.caption)
                Slider(value: Binding(
                    get: { tetherVM.settings.manualFocusPosition },
                    set: { pos in
                        tetherVM.updateSettings {
                            $0.focusMode = .manual
                            $0.manualFocusPosition = pos
                        }
                    }
                ), in: 0...1)
            }
            .disabled(!supportsProHardwareControls)
            .opacity(supportsProHardwareControls ? 1.0 : 0.42)
        }
    }

    private var whiteBalanceAndLightSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("White Balance & Light").font(.subheadline.bold())
            HStack {
                Text("WB").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("WB", selection: Binding(
                    get: { tetherVM.settings.whiteBalanceMode },
                    set: { wb in tetherVM.updateSettings { $0.whiteBalanceMode = wb } }
                )) {
                    ForEach(WhiteBalanceMode.allCases, id: \.self) { wb in
                        Text(wb.rawValue.capitalized).tag(wb)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
            }
            if tetherVM.settings.whiteBalanceMode == .custom {
                HStack {
                    Text("\(tetherVM.settings.kelvin)K").font(.caption.monospaced())
                    Slider(value: Binding(
                        get: { Double(tetherVM.settings.kelvin) },
                        set: { k in tetherVM.updateSettings { $0.kelvin = Int(k) } }
                    ), in: 2500...10000)
                }
            }
            HStack {
                Text("Flash").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Flash", selection: Binding(
                    get: { tetherVM.settings.flashMode },
                    set: { f in tetherVM.updateSettings { $0.flashMode = f } }
                )) {
                    ForEach(FlashMode.allCases, id: \.self) { f in
                        Text(f.rawValue.capitalized).tag(f)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.segmented)
                .frame(width: 190)
            }
            if tetherVM.capabilities.hasTorch {
                HStack {
                    Text("Torch").font(.caption)
                    Slider(value: Binding(
                        get: { tetherVM.settings.torchLevel },
                        set: { level in tetherVM.updateSettings { $0.torchLevel = level } }
                    ), in: 0...1)
                }
            }
        }
    }

    private var captureAndSaveSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Shutter & Apple Photos").font(.subheadline.bold())
            HStack {
                Text("Trigger").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Trigger", selection: $tetherVM.triggerMode) {
                    Text("Single").tag(TriggerMode.single)
                    Text("3s Timer").tag(TriggerMode.timer3s)
                    Text("10s Timer").tag(TriggerMode.timer10s)
                    Text("AEB 3-Shot").tag(TriggerMode.aeb3Bracket)
                    Text("Interval").tag(TriggerMode.intervalometer)
                }
                .labelsHidden()
                .controlSize(.small)
                .pickerStyle(.menu)
            }

            HStack {
                Text("Save").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Save", selection: Binding(
                    get: { tetherVM.settings.saveTarget },
                    set: { t in tetherVM.updateSettings { $0.saveTarget = t } }
                )) {
                    Text("iPhone Photos (iCloud)").tag(SaveTarget.iPhoneApplePhotos)
                    Text("Mac Photos (Direct)").tag(SaveTarget.macApplePhotosDirect)
                }
                .labelsHidden()
                .controlSize(.small)
            }
            .disabled(!supportsProHardwareControls)
            .opacity(supportsProHardwareControls ? 1.0 : 0.42)

            TextField("Album", text: Binding(
                get: { tetherVM.settings.albumName },
                set: { name in tetherVM.updateSettings { $0.albumName = name } }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption)

            Button {
                tetherVM.triggerCapture()
            } label: {
                Label("Shutter (Space)", systemImage: "camera.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.83, green: 0.64, blue: 0.35))
        }
    }
}
