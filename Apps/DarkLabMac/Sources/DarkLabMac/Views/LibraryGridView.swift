import DarkLabCore
import DarkLabPhotos
import SwiftUI

public struct LibraryGridView: View {
    @Bindable var vm: StudioViewModel

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: vm.libraryColumnsPerRow)
    }

    public var body: some View {
        VStack(spacing: 0) {
            aiMagicToolbar
            if !vm.cullResultsByAssetId.isEmpty {
                Divider()
                cullResultsBar
            }
            Divider()
            GeometryReader { geo in
                let thumbHeight = LibraryGridLayoutMath.thumbnailHeight(
                    containerWidth: geo.size.width,
                    columns: vm.libraryColumnsPerRow
                )
                ScrollView {
                    LazyVGrid(columns: gridColumns, spacing: 12) {
                        ForEach(vm.filteredLibraryAssets) { asset in
                            assetCard(asset, thumbHeight: thumbHeight)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Color(red: 0.086, green: 0.086, blue: 0.098))
    }

    private var aiMagicToolbar: some View {
        HStack(spacing: 8) {
            Button { vm.showSmartCullSheet = true } label: {
                let selCount = vm.cullTargetAssetsForSelection.count
                Label(selCount >= 2 ? "AI Cull (\(selCount))" : "AI Cull", systemImage: "checkmark.circle.badge.questionmark")
            }
            Button { Task { await vm.runAIAutoDevelopOnSelection() } } label: {
                Label("AI Auto-Develop", systemImage: "wand.and.stars")
            }
            Button { vm.showToneMatchSheet = true } label: {
                Label("Tone Match", systemImage: "person.crop.rectangle.stack")
            }
            Button { vm.showStyleMatchSheet = true } label: {
                Label("Style Match", systemImage: "paintpalette")
            }
            Button { vm.showBatchCropSheet = true } label: {
                Label("Smart Crop", systemImage: "crop")
            }
            Button { vm.showPrintExportSheet = true } label: {
                Label("A4/A3 Print & Upscale", systemImage: "printer")
            }
            Spacer(minLength: 8)
            thumbnailSizeControls
            if case .applePhotos = vm.activeSource {
                Button { Task { await vm.refreshActiveApplePhotosSource() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh Apple Photos")
            }
            Text("\(vm.selectedAssets.count) selected")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(red: 0.12, green: 0.12, blue: 0.14))
    }

    private var thumbnailSizeControls: some View {
        HStack(spacing: 4) {
            Button { vm.decreaseLibraryThumbnailSize() } label: {
                Image(systemName: "minus")
            }
            .disabled(vm.libraryColumnsPerRow >= LibraryGridLayoutMath.maxColumns)
            .help("Smaller Thumbnails")

            Slider(
                value: Binding(
                    get: { LibraryGridLayoutMath.sliderValue(forColumns: vm.libraryColumnsPerRow) },
                    set: { vm.setLibraryColumnsPerRow(LibraryGridLayoutMath.columns(forSliderValue: $0)) }
                ),
                in: Double(LibraryGridLayoutMath.minColumns)...Double(LibraryGridLayoutMath.maxColumns),
                step: 1
            )
            .frame(width: 96)
            .controlSize(.mini)

            Button { vm.increaseLibraryThumbnailSize() } label: {
                Image(systemName: "plus")
            }
            .disabled(vm.libraryColumnsPerRow <= LibraryGridLayoutMath.minColumns)
            .help("Larger Thumbnails")

            Text("\(vm.libraryColumnsPerRow)/row")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private var cullResultsBar: some View {
        let summary = vm.cullSummary
        return HStack(spacing: 10) {
            Text("AI Cull").font(.caption.bold()).foregroundStyle(.secondary)
            Picker("Mode", selection: Binding(
                get: { vm.cullStrictnessMode },
                set: { vm.rerankCachedCull(mode: $0) }
            )) {
                ForEach(CullStrictnessMode.allCases, id: \.self) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 170)

            Picker("Filter", selection: $vm.libraryCullFilter) {
                Text("All (\(summary.totalCount))").tag(LibraryCullFilter.all)
                Text("Kept (\(summary.keptCount))").tag(LibraryCullFilter.kept)
                Text("Filtered Out (\(summary.rejectedCount))").tag(LibraryCullFilter.rejected)
            }
            .pickerStyle(.segmented)
            .frame(width: 280)

            Spacer(minLength: 8)
            Button("Select Kept") { vm.selectCulledDecision(.keep) }
                .disabled(summary.keptCount == 0)
            Button("Select Rejected") { vm.selectCulledDecision(.reject) }
                .disabled(summary.rejectedCount == 0)
            Button { vm.clearCullResults() } label: { Image(systemName: "xmark.circle") }
                .help("Clear AI Cull Results")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(red: 0.105, green: 0.105, blue: 0.125))
    }

    private func assetCard(_ asset: PhotoAssetItem, thumbHeight: Double) -> some View {
        let isSelected = vm.selectedAssetIds.contains(asset.id)
        let cull = vm.cullResultsByAssetId[asset.id]
        let compact = vm.libraryColumnsPerRow >= 9
        return VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            ZStack(alignment: .topTrailing) {
                Color.white.opacity(0.05)
                    .frame(height: thumbHeight)
                    .overlay {
                        thumbnailImage(for: asset)
                            .opacity(cull?.decision == .reject ? 0.52 : 1.0)
                    }
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                HStack(spacing: 4) {
                    if asset.isProRAW { badge("RAW", color: .orange) }
                    if let cull, cull.groupSize > 1, cull.isBurstWinner { badge("BEST", color: .orange) }
                    if let cull { badge(cull.decision.rawValue.uppercased(), color: cullColor(cull.decision)) }
                }
                .padding(compact ? 4 : 6)
            }
            HStack {
                Text(displayLabel(for: asset))
                    .font(compact ? .caption2 : .caption)
                    .lineLimit(1)
                Spacer()
                if vm.recipesByAssetId[asset.id] != nil && vm.recipesByAssetId[asset.id] != .identity {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption2)
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                }
            }
            if !compact, let reason = cull?.defectReason {
                Text(reason).font(.caption2).foregroundStyle(.red).lineLimit(1)
            } else if !compact, let warn = cull?.warningFlags.first?.label {
                Text(warn).font(.caption2).foregroundStyle(.orange).lineLimit(1)
            } else if !compact, cull != nil {
                Text("Clean").font(.caption2).foregroundStyle(.green).lineLimit(1)
            }
        }
        .padding(compact ? 5 : 8)
        .background(isSelected ? Color.accentColor.opacity(0.22) : Color(red: 0.13, green: 0.13, blue: 0.15))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? Color(red: 0.83, green: 0.64, blue: 0.35) : .white.opacity(0.08), lineWidth: isSelected ? 2 : 1))
        .onTapGesture(count: 2) {
            Task { await vm.openAsset(asset, enterDevelop: true) }
        }
        .onTapGesture {
            if NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift) {
                if isSelected { vm.selectedAssetIds.remove(asset.id) } else { vm.selectedAssetIds.insert(asset.id) }
            } else {
                vm.selectedAssetIds = [asset.id]
            }
            vm.activeAssetId = asset.id
        }
        .task(id: asset.id) {
            await vm.ensureThumbnail(for: asset)
        }
    }

    @ViewBuilder
    private func thumbnailImage(for asset: PhotoAssetItem) -> some View {
        if let cg = vm.thumbnails[asset.id] {
            Image(decorative: cg, scale: 2.0)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
        } else {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .overlay(ProgressView().controlSize(.small))
        }
    }

    private func displayLabel(for asset: PhotoAssetItem) -> String {
        let stem = (asset.filename as NSString).deletingPathExtension
        let isUUID = stem.count == 36 && stem.split(separator: "-").map(\.count) == [8, 4, 4, 4, 12]
        if isUUID {
            return Self.dateFormatter.string(from: asset.creationDate)
        }
        return asset.filename
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(color.opacity(0.85), in: Capsule())
            .foregroundStyle(.white)
    }

    private func cullColor(_ d: CullDecision) -> Color {
        switch d {
        case .keep: return .green
        case .maybe: return .yellow
        case .reject: return .red
        }
    }
}
