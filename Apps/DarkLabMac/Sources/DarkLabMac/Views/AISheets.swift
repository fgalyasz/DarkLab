import DarkLabAI
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import SwiftUI

public struct SmartCullSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var weights = CullWeights()
    @State private var analyzedInputs: [CullInput] = []
    @State private var results: [CullResult] = []
    @State private var isAnalyzing = false

    public init(vm: StudioViewModel) { self.vm = vm }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Smart AI Culling — Select Best Shots").font(.headline)
            HStack(spacing: 16) {
                weightSlider("Sharpness", value: $weights.sharpness)
                weightSlider("Eyes Open", value: $weights.eyesOpen)
                weightSlider("Exposure", value: $weights.exposure)
                weightSlider("Framing", value: $weights.framing)
            }
            if isAnalyzing {
                ProgressView("Analyzing photos on-device…")
            } else {
                List(results) { res in
                    HStack {
                        Text(vm.assets.first(where: { $0.id == res.id })?.filename ?? res.id)
                        Spacer()
                        if res.isBurstWinner { Text("BURST WINNER").font(.caption2.bold()).foregroundStyle(.orange) }
                        Text(String(format: "%.0f%%", res.score * 100)).monospacedDigit()
                        Text(res.decision.rawValue.uppercased())
                            .font(.caption.bold())
                            .foregroundStyle(res.decision == .keep ? .green : (res.decision == .reject ? .red : .yellow))
                    }
                }
                .frame(height: 220)
            }
            HStack {
                Button("Re-Analyze") { Task { await runAnalysis() } }
                Button("Favorite Picks") { Task { await favoritePicksInPhotos() } }
                Button("Create 'DarkLab Selects' Album") { Task { await createSelectsAlbum() } }
                Spacer()
                Button("Select Picks in Grid") {
                    let keeps = Set(results.filter { $0.decision == .keep }.map(\.id))
                    if !keeps.isEmpty { vm.selectedAssetIds = keeps }
                    for r in results { vm.cullResultsByAssetId[r.id] = r }
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                Button("Close") { dismiss() }
            }
        }
        .padding(20)
        .frame(width: 620)
        .task { await runAnalysis() }
        .onChange(of: weights) { _, _ in rerank() }
    }

    private func weightSlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption2)
            Slider(value: value, in: 0...1)
        }
    }

    private func runAnalysis() async {
        isAnalyzing = true
        defer { isAnalyzing = false }
        var inputs: [CullInput] = []
        for asset in vm.assets {
            if let cg = await vm.loadCGImage(for: asset) {
                let m = await CullMetricExtractor.analyze(cgImage: cg)
                inputs.append(CullInput(id: asset.id, captureDate: asset.creationDate, metrics: m))
            }
        }
        analyzedInputs = inputs
        results = CullScorer.rank(inputs, weights: weights)
    }

    private func rerank() {
        guard !analyzedInputs.isEmpty else { return }
        results = CullScorer.rank(analyzedInputs, weights: weights)
    }

    private func photoKitKeepIds() -> [String] {
        let keepSet = Set(results.filter { $0.decision == .keep }.map(\.id))
        return vm.assets.filter { keepSet.contains($0.id) && $0.localURL == nil }.map(\.id)
    }

    private func favoritePicksInPhotos() async {
        let ids = photoKitKeepIds()
        guard !ids.isEmpty else {
            vm.statusBanner = "Favorite sync applies to Apple Photos library assets."
            return
        }
        try? await PhotoLibraryActions.setFavorites(assetIds: ids, isFavorite: true)
        vm.statusBanner = "Marked \(ids.count) AI picks as Apple Photos Favorites"
    }

    private func createSelectsAlbum() async {
        let ids = photoKitKeepIds()
        guard !ids.isEmpty else {
            vm.statusBanner = "Album creation applies to Apple Photos library assets."
            return
        }
        try? await PhotoLibraryActions.createAlbum(named: "DarkLab Selects", assetIds: ids)
        vm.statusBanner = "Created 'DarkLab Selects' album with \(ids.count) picks"
    }
}

public struct ToneMatchSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var anchor: ToneMatchAnchor = .skinTones
    @State private var strength: Double = 0.85
    @State private var heroId: String = ""
    @State private var applyToWholeAlbum = false
    @State private var warningText: String?

    public init(vm: StudioViewModel) { self.vm = vm }

    private var candidateAssets: [PhotoAssetItem] {
        applyToWholeAlbum ? vm.assets : vm.targetAssetsForAI
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Semantic Batch Tone Matching").font(.headline)
            Picker("Match Anchor", selection: $anchor) {
                ForEach(ToneMatchAnchor.allCases, id: \.self) { a in
                    Text(a.rawValue).tag(a)
                }
            }
            .pickerStyle(.segmented)
            Toggle("Match Entire Album (\(vm.assets.count) photos)", isOn: $applyToWholeAlbum)
            Picker("Reference (Hero) Photo", selection: $heroId) {
                ForEach(candidateAssets) { a in
                    Text(a.filename).tag(a.id)
                }
            }
            HStack {
                Text("Match Strength: \(Int(strength * 100))%")
                Slider(value: $strength, in: 0...1)
            }
            if let warningText {
                Text(warningText).font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Apply Tone Match") { Task { await applyMatch() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 540)
        .onAppear {
            applyToWholeAlbum = vm.selectedAssets.count < 2
            heroId = vm.activeAssetId ?? vm.selectedAssets.first?.id ?? vm.assets.first?.id ?? ""
        }
    }

    private func applyMatch() async {
        let targets = candidateAssets
        guard let hero = vm.assets.first(where: { $0.id == heroId }),
              let heroCG = await vm.loadCurrentRenderedCGImage(for: hero) else { return }
        let refStats = SemanticTargetSampler.sample(cgImage: heroCG, anchor: anchor)
        var mixedCount = 0
        var matchedCount = 0
        for asset in targets where asset.id != hero.id {
            if let cg = await vm.loadCurrentRenderedCGImage(for: asset) {
                let tgt = SemanticTargetSampler.sample(cgImage: cg, anchor: anchor)
                let base = vm.recipesByAssetId[asset.id] ?? .identity
                let outcome = ToneMatchSolver.solve(reference: refStats, target: tgt, baseRecipe: base, anchor: anchor, strength: strength)
                if outcome.warning == .mixedLighting { mixedCount += 1 }
                vm.recordBatchEdit(
                    for: asset.id,
                    recipe: outcome.recipe,
                    label: "Tone Match",
                    detail: anchor.rawValue,
                    actionKind: .aiToneMatch
                )
                matchedCount += 1
            }
        }
        vm.reRenderActive()
        vm.statusBanner = mixedCount > 0 ? "Tone matched \(matchedCount) photos (\(mixedCount) mixed-lighting warning)" : "Tone matched \(matchedCount) photos"
        dismiss()
    }
}

public struct StyleMatchSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedStyle: StyleSignature = CuratedLooks.vintageWarmFilm
    @State private var intensity: Double = 0.85
    @State private var protectSkin = true

    public init(vm: StudioViewModel) { self.vm = vm }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cohesive Batch Style & Look Matching").font(.headline)
            Picker("Curated Style", selection: $selectedStyle) {
                ForEach(CuratedLooks.all) { s in
                    Text(s.name).tag(s)
                }
            }
            HStack {
                Text("Style Intensity: \(Int(intensity * 100))%")
                Slider(value: $intensity, in: 0...1)
            }
            Toggle("Protect Skin Tones (Vision Face Guard)", isOn: $protectSkin)
            HStack {
                Button("Match Current Photo Look") { Task { await extractFromActive() } }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Apply to Series") { Task { await applyStyle() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    private func extractFromActive() async {
        guard let asset = vm.activeAsset, let cg = await vm.loadCurrentRenderedCGImage(for: asset) else { return }
        selectedStyle = ReferenceStyleExtractor.extract(from: cg, name: "From \(asset.filename)")
    }

    private func applyStyle() async {
        let targets = vm.targetAssetsForAI
        for asset in targets {
            let base = vm.recipesByAssetId[asset.id] ?? .identity
            var stats: OKLabStats? = nil
            if let cg = await vm.loadCurrentRenderedCGImage(for: asset) {
                stats = SemanticTargetSampler.sample(cgImage: cg, anchor: .globalTone)
            }
            let updated = StyleApplier.apply(
                style: selectedStyle,
                to: base,
                normalizedStats: stats,
                intensity: intensity,
                protectSkinTones: protectSkin
            )
            vm.recordBatchEdit(
                for: asset.id,
                recipe: updated,
                label: "Style: \(selectedStyle.name)",
                detail: "\(Int(intensity * 100))%",
                actionKind: .aiStyleMatch
            )
        }
        vm.reRenderActive()
        vm.statusBanner = "Applied '\(selectedStyle.name)' to \(targets.count) photo(s)"
        dismiss()
    }
}

public struct BatchCropSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var preset: AspectRatioPreset = .ratio4x5
    @State private var rule: CompositionRule = .highlightSubject
    @State private var levelHorizon = true

    public init(vm: StudioViewModel) { self.vm = vm }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Uniform Aspect-Ratio Smart AI Batch Crop").font(.headline)
            Picker("Target Aspect Ratio", selection: $preset) {
                ForEach([AspectRatioPreset.ratio4x5, .ratio3x2, .ratio1x1, .ratio16x9, .ratio5x4], id: \.self) { p in
                    Text(p.rawValue).tag(p)
                }
            }
            .pickerStyle(.segmented)
            Picker("Composition Goal", selection: $rule) {
                ForEach(CompositionRule.allCases, id: \.self) { r in
                    Text(r.rawValue).tag(r)
                }
            }
            Toggle("Auto-Level Horizon (Inscribed Bounds)", isOn: $levelHorizon)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Crop \(vm.targetAssetsForAI.count) Photo(s)") { Task { await applyCrop() } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    private func applyCrop() async {
        let ratio = numericRatio(for: preset)
        let targets = vm.targetAssetsForAI
        for asset in targets {
            if let cg = await vm.loadCurrentRenderedCGImage(for: asset, includeCrop: false) {
                let anchors = CropAnchorDetector.detect(in: cg)
                let imgAspect = Double(cg.width) / Double(max(cg.height, 1))
                var recipe = vm.recipesByAssetId[asset.id] ?? .identity
                recipe.geometry = SmartCropSolver.solve(
                    anchors: anchors,
                    imageAspect: imgAspect,
                    targetAspect: ratio,
                    rule: rule,
                    levelHorizon: levelHorizon,
                    preserving: recipe.geometry
                )
                recipe.enabledSections.geometry = true
                if levelHorizon { recipe.enabledSections.straighten = true }
                vm.recordBatchEdit(
                    for: asset.id,
                    recipe: recipe,
                    label: "Smart Crop",
                    detail: preset.rawValue,
                    actionKind: .aiSmartCrop
                )
            }
        }
        vm.reRenderActive()
        vm.statusBanner = "Smart AI Crop (\(preset.rawValue)) applied to \(targets.count) photo(s)"
        dismiss()
    }

    private func numericRatio(for p: AspectRatioPreset) -> Double {
        switch p {
        case .ratio4x5: return 0.8
        case .ratio3x2: return 1.5
        case .ratio1x1: return 1.0
        case .ratio16x9: return 16.0 / 9.0
        case .ratio5x4: return 1.25
        case .original, .custom: return 1.5
        }
    }
}

public struct PrintExportSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var target: PrintTarget = .a4
    @State private var upscale: UpscaleFactor = .x2
    @State private var deSmartphone = true
    @State private var media: PrintMediaType = .matte
    @State private var profile: OutputColorProfile = .displayP3
    @State private var format: ExportImageFormat = .jpeg

    public init(vm: StudioViewModel) { self.vm = vm }

    private var report: PrintReadinessReport {
        let w = Int(vm.renderedCI?.extent.width ?? CGFloat(vm.activeAsset?.pixelWidth ?? 1600))
        let h = Int(vm.renderedCI?.extent.height ?? CGFloat(vm.activeAsset?.pixelHeight ?? 1200))
        return PrintMath.evaluate(croppedSize: PixelSize(width: w * upscale.rawValue, height: h * upscale.rawValue), target: target)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A4 / A3 Print Readiness & AI Super Resolution").font(.headline)
            Picker("Print Target", selection: $target) {
                ForEach(PrintTarget.allCases, id: \.self) { t in
                    Text(t.label).tag(t)
                }
            }
            HStack {
                Text("Effective DPI: \(report.effectiveDPI) DPI")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(report.status == .ready ? .green : .orange)
                Spacer()
                Text(report.status == .ready ? "Print-Ready (300+ DPI)" : "Recommend \(report.recommendedUpscale.rawValue)x AI Upscale")
                    .font(.caption.bold())
            }
            Picker("AI Super Resolution", selection: $upscale) {
                Text("1x (Original)").tag(UpscaleFactor.x1)
                Text("2x AI Upscale").tag(UpscaleFactor.x2)
                Text("4x AI Upscale").tag(UpscaleFactor.x4)
            }
            .pickerStyle(.segmented)
            Toggle("De-Smartphone Halo Cleanup & Camera Detail", isOn: $deSmartphone)
            HStack {
                Picker("Paper", selection: $media) {
                    Text("Matte").tag(PrintMediaType.matte)
                    Text("Glossy").tag(PrintMediaType.glossy)
                }
                Picker("ICC Profile", selection: $profile) {
                    Text("Display P3").tag(OutputColorProfile.displayP3)
                    Text("sRGB").tag(OutputColorProfile.sRGB)
                    Text("Adobe RGB").tag(OutputColorProfile.adobeRGB)
                }
                Picker("Format", selection: $format) {
                    Text("JPEG").tag(ExportImageFormat.jpeg)
                    Text("TIFF 16-bit").tag(ExportImageFormat.tiff)
                    Text("HEIF").tag(ExportImageFormat.heif)
                }
            }
            HStack {
                Button("AI Models…") { vm.showModelPacksSheet = true }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save Upscaled") { Task { await saveUpscaledActive() } }
                Button("Export Print File…") { exportToPanel() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 560)
    }

    private func exportToPanel() {
        guard let orig = vm.activeOriginalCI else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(vm.activeAsset?.filename ?? "DarkLab")-print.\(format.rawValue)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var recipe = vm.activeRecipe
        recipe.printIntent = PrintIntentSettings(upscaleFactor: upscale, deSmartphone: deSmartphone, media: media, colorProfile: profile)
        let rendered = RenderPipeline.render(orig, recipe: recipe)
        let upscaled = TiledSuperResEngine.upscale(rendered, scale: upscale, deSmartphone: deSmartphone)
        do {
            try PrintExporter.export(upscaled, recipe: .identity, format: format, to: url)
            vm.statusBanner = "Exported print-ready file to \(url.lastPathComponent)"
            dismiss()
        } catch {
            vm.statusBanner = "Export failed: \(error.localizedDescription)"
        }
    }

    private func saveUpscaledActive() async {
        var r = vm.activeRecipe
        r.printIntent = PrintIntentSettings(upscaleFactor: upscale, deSmartphone: deSmartphone, media: media, colorProfile: profile)
        vm.updateRecipe(r, label: "Print Intent (\(upscale.rawValue)x)")
        await vm.saveActive()
        dismiss()
    }
}

public struct UpdateSheet: View {
    @Bindable var updateVM: UpdateViewModel
    @Environment(\.dismiss) private var dismiss

    public init(updateVM: UpdateViewModel) { self.updateVM = updateVM }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Software Update Available").font(.headline)
            if let rel = updateVM.availableRelease {
                Text("DarkLab \(rel.version) is ready (current: \(updateVM.currentVersion)).")
                ScrollView {
                    Text(rel.notes.isEmpty ? "Bug fixes and improvements." : rel.notes)
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 120)
            }
            if let msg = updateVM.statusMessage {
                Text(msg).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Skip Version") { updateVM.skipCurrentOffer(); dismiss() }
                Spacer()
                Button("Later") { dismiss() }
                Button("Install & Relaunch") { Task { await updateVM.downloadAndInstall() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(updateVM.isDownloading)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
