import DarkLabCore
import DarkLabPhotos
import SwiftUI

public struct SelectivePasteSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedGroups: Set<RecipeGroup> = Set(RecipeGroup.allCases.filter { $0 != .geometry })

    public init(vm: StudioViewModel) { self.vm = vm }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Selective Copy & Paste").font(.headline)
            HStack {
                Button("Select All") { selectedGroups = Set(RecipeGroup.allCases) }
                Button("Select None") { selectedGroups.removeAll() }
            }
            .controlSize(.small)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                ForEach(RecipeGroup.allCases, id: \.self) { group in
                    Toggle(groupLabel(group), isOn: Binding(
                        get: { selectedGroups.contains(group) },
                        set: { on in
                            if on { selectedGroups.insert(group) } else { selectedGroups.remove(group) }
                        }
                    ))
                    .toggleStyle(.checkbox)
                }
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Paste to \(vm.selectedAssets.count) Photo(s)") {
                    vm.pasteSelectedGroups(selectedGroups)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedGroups.isEmpty || vm.clipboardRecipe == nil)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func groupLabel(_ group: RecipeGroup) -> String {
        switch group {
        case .whiteBalance: return "White Balance"
        case .tone: return "Basic Tone"
        case .presence: return "Presence"
        case .toneCurve: return "Tone Curve"
        case .hsl: return "8-Band HSL"
        case .colorGrading: return "Color Grading"
        case .detail: return "Detail & NR"
        case .geometry: return "Crop & Geometry"
        case .masks: return "Local Masks"
        case .vignette: return "Vignette"
        case .filmGrain: return "Film Grain"
        case .printIntent: return "Print Intent"
        }
    }
}

public struct BatchSaveSheet: View {
    @Bindable var vm: StudioViewModel
    @Environment(\.dismiss) private var dismiss

    public init(vm: StudioViewModel) { self.vm = vm }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Batch Save Back to Apple Photos / Sidecar").font(.headline)
            if let p = vm.batchSaveProgress {
                ProgressView(value: p.fraction) {
                    Text("Saving \(p.completed) of \(p.total) modified photo(s)…")
                }
            } else {
                Text("Ready to save \(vm.modifiedAssetIds.count) modified photo(s).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let summary = vm.batchSaveSummary {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Saved: \(summary.succeededIds.count) photo(s)")
                        .foregroundStyle(.green)
                    if !summary.failedIds.isEmpty {
                        Text("Failed: \(summary.failedIds.count) photo(s)")
                            .foregroundStyle(.red)
                    }
                }
                .font(.caption.bold())
            }
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
