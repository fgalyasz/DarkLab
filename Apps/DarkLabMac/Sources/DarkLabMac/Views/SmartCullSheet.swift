import DarkLabAI
import DarkLabCore
import DarkLabPhotos
import SwiftUI

public struct SmartCullSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scope: CullScope
    @State private var mode: CullStrictnessMode
    @State private var resultFilter: LibraryCullFilter = .all
    @State private var weights = CullWeights()
    @State private var analyzedInputs: [CullInput] = []
    @State private var results: [CullResult] = []
    @State private var isAnalyzing = false
    @State private var showWeights = false

    public init(vm: StudioViewModel) {
        self.vm = vm
        let sel = vm.cullTargetAssetsForSelection
        let initialScope: CullScope = sel.count >= 2 ? .selected : .all
        let initialMode = vm.cullStrictnessMode
        let targets = initialScope == .selected ? sel : vm.assets
        let cached = targets.compactMap { vm.cullAnalyzedInputsByAssetId[$0.id] }
        _scope = State(initialValue: initialScope)
        _mode = State(initialValue: initialMode)
        if !targets.isEmpty && cached.count == targets.count {
            _analyzedInputs = State(initialValue: cached)
            _results = State(initialValue: CullScorer.rank(cached, mode: initialMode))
        }
    }

    private var targetAssets: [PhotoAssetItem] {
        scope == .selected ? vm.cullTargetAssetsForSelection : vm.assets
    }

    private var summary: CullSummary {
        CullSummary.summarize(results)
    }

    private var filteredResults: [CullResult] {
        switch resultFilter {
        case .all: return results
        case .kept: return results.filter { $0.decision == .keep }
        case .rejected: return results.filter { $0.decision == .reject }
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            modeSection
            summaryAndFilterSection
            weightsDisclosure
            resultsListSection
            footerSection
        }
        .padding(20)
        .frame(width: 760)
        .background(Color(red: 0.11, green: 0.11, blue: 0.13))
        .task { await runAnalysis(forceReanalyze: false) }
        .onChange(of: scope) { _, _ in Task { await runAnalysis(forceReanalyze: false) } }
        .onChange(of: mode) { _, _ in rerank() }
        .onChange(of: weights) { _, _ in rerank() }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("AI Photo Culling").font(.headline)
                Text("On-device visual quality & duplicate evaluation").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Scope", selection: $scope) {
                Text("Selected (\(vm.cullTargetAssetsForSelection.count))").tag(CullScope.selected)
                Text("All Photos (\(vm.assets.count))").tag(CullScope.all)
            }
            .pickerStyle(.segmented)
            .frame(width: 260)
            .disabled(vm.cullTargetAssetsForSelection.isEmpty)
        }
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Culling Mode", selection: $mode) {
                ForEach(CullStrictnessMode.allCases, id: \.self) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            Text(mode.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var summaryAndFilterSection: some View {
        HStack(spacing: 10) {
            kpiPill("Kept", count: summary.keptCount, color: .green)
            kpiPill("Filtered Out", count: summary.rejectedCount, color: .red)
            kpiPill("Duplicates", count: summary.duplicateRejectedCount, color: .orange)
            kpiPill("Groups", count: summary.similarityGroupCount, color: .blue)
            Spacer()
            Picker("Filter", selection: $resultFilter) {
                ForEach(LibraryCullFilter.allCases, id: \.self) { f in
                    Text(f.title).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 240)
        }
    }

    private func kpiPill(_ title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(title): \(count)").font(.caption.monospacedDigit())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.06), in: Capsule())
    }

    private var weightsDisclosure: some View {
        DisclosureGroup("Advanced Quality Weights", isExpanded: $showWeights) {
            HStack(spacing: 16) {
                weightSlider("Sharpness", value: $weights.sharpness)
                weightSlider("Eyes Open", value: $weights.eyesOpen)
                weightSlider("Exposure", value: $weights.exposure)
                weightSlider("Framing", value: $weights.framing)
            }
            .padding(.top, 6)
        }
        .font(.caption)
    }

    private func weightSlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption2)
            Slider(value: value, in: 0...1)
        }
    }

    @ViewBuilder
    private var resultsListSection: some View {
        if isAnalyzing {
            ProgressView("Evaluating \(targetAssets.count) photo(s) on-device…")
                .frame(maxWidth: .infinity, minHeight: 240)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(filteredResults) { res in
                        resultRow(res)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(8)
            }
            .frame(height: 250)
            .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func resultRow(_ res: CullResult) -> some View {
        HStack(spacing: 10) {
            rowThumbnail(for: res.id)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(assetFilename(for: res.id)).font(.callout.weight(.medium)).lineLimit(1)
                    if res.groupSize > 1 { groupBadge(for: res) }
                }
                flagPillsRow(for: res)
            }
            Spacer()
            Text(String(format: "%.0f%%", res.score * 100)).font(.callout.monospacedDigit())
            decisionBadge(res.decision)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func rowThumbnail(for id: String) -> some View {
        if let cg = vm.thumbnails[id] {
            Image(decorative: cg, scale: 2.0)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 44, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        } else {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.white.opacity(0.08))
                .frame(width: 44, height: 32)
        }
    }

    private func groupBadge(for res: CullResult) -> some View {
        let label = res.isBurstWinner ? "Group \(res.burstGroupIndex + 1) • Best" : "Group \(res.burstGroupIndex + 1) • Dup"
        let color: Color = res.isBurstWinner ? .orange : .secondary
        return Text(label)
            .font(.caption2.bold())
            .foregroundStyle(color)
    }

    private func flagPillsRow(for res: CullResult) -> some View {
        HStack(spacing: 4) {
            ForEach(res.defectFlags.prefix(3), id: \.self) { flag in
                pill(flag.label, color: .red)
            }
            ForEach(res.warningFlags.prefix(2), id: \.self) { flag in
                pill(flag.label, color: .orange)
            }
            if res.defectFlags.isEmpty && res.warningFlags.isEmpty {
                Text("Clean").font(.caption2).foregroundStyle(.green)
            }
        }
    }

    private func pill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private func decisionBadge(_ decision: CullDecision) -> some View {
        let color: Color = decision == .keep ? .green : .red
        return Text(decision == .keep ? "KEEP" : "REJECT")
            .font(.caption2.bold())
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.85), in: Capsule())
            .foregroundStyle(.white)
    }

    private var footerSection: some View {
        HStack(spacing: 8) {
            Button("Re-Analyze") { Task { await runAnalysis(forceReanalyze: true) } }
            Button("Favorite Keeps") { Task { await favoritePicksInPhotos() } }
            Button("Selects Album") { Task { await createSelectsAlbum() } }
            Spacer()
            Button("Select Rejected") { applyAndDismiss(selectDecision: .reject) }
                .disabled(summary.rejectedCount == 0)
            Button("Apply & Select (\(summary.keptCount))") { applyAndDismiss(selectDecision: .keep) }
                .buttonStyle(.borderedProminent)
            Button("Close") { dismiss() }
        }
    }

    private func applyAndDismiss(selectDecision: CullDecision) {
        vm.applyCullResults(results, mode: mode, analyzedInputs: analyzedInputs, replaceExisting: true)
        vm.selectCulledDecision(selectDecision)
        dismiss()
    }

    private func assetFilename(for id: String) -> String {
        vm.assets.first(where: { $0.id == id })?.filename ?? id
    }

    private func runAnalysis(forceReanalyze: Bool) async {
        let targets = targetAssets
        guard !targets.isEmpty else { analyzedInputs = []; results = []; return }
        if !forceReanalyze {
            let cached = targets.compactMap { vm.cullAnalyzedInputsByAssetId[$0.id] }
            if cached.count == targets.count {
                analyzedInputs = cached
                results = CullScorer.rank(cached, mode: mode, weights: weights)
                return
            }
        }
        await analyzeMissingTargets(targets, forceReanalyze: forceReanalyze)
    }

    private func analyzeMissingTargets(_ targets: [PhotoAssetItem], forceReanalyze: Bool) async {
        isAnalyzing = true
        defer { isAnalyzing = false }
        var inputs: [CullInput] = []
        for asset in targets {
            if !forceReanalyze, let cached = vm.cullAnalyzedInputsByAssetId[asset.id] {
                inputs.append(cached)
            } else if let cg = await vm.loadCGImage(for: asset) {
                let m = await CullMetricExtractor.analyze(cgImage: cg)
                let input = CullInput(id: asset.id, captureDate: asset.creationDate, metrics: m)
                vm.cullAnalyzedInputsByAssetId[asset.id] = input
                inputs.append(input)
            }
        }
        analyzedInputs = inputs
        results = CullScorer.rank(inputs, mode: mode, weights: weights)
    }

    private func rerank() {
        guard !analyzedInputs.isEmpty else { return }
        results = CullScorer.rank(analyzedInputs, mode: mode, weights: weights)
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
