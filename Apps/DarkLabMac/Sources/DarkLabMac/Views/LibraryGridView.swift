import DarkLabCore
import DarkLabPhotos
import SwiftUI

public struct LibraryGridView: View {
    @Bindable var vm: StudioViewModel
    private let columns = [GridItem(.adaptive(minimum: 170, maximum: 230), spacing: 14)]

    public init(vm: StudioViewModel) {
        self.vm = vm
    }

    public var body: some View {
        VStack(spacing: 0) {
            aiMagicToolbar
            Divider()
            ScrollView {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(vm.assets) { asset in
                        assetCard(asset)
                    }
                }
                .padding(16)
            }
        }
        .background(Color(red: 0.086, green: 0.086, blue: 0.098))
    }

    private var aiMagicToolbar: some View {
        HStack(spacing: 10) {
            Button { vm.showSmartCullSheet = true } label: {
                Label("AI Cull", systemImage: "checkmark.circle.badge.questionmark")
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
            Spacer()
            Text("\(vm.selectedAssets.count) selected")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(red: 0.12, green: 0.12, blue: 0.14))
    }

    private func assetCard(_ asset: PhotoAssetItem) -> some View {
        let isSelected = vm.selectedAssetIds.contains(asset.id)
        let cull = vm.cullResultsByAssetId[asset.id]
        return VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Color.white.opacity(0.05)
                    .frame(height: 155)
                    .overlay {
                        thumbnailImage(for: asset)
                    }
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                HStack(spacing: 4) {
                    if asset.isProRAW { badge("RAW", color: .orange) }
                    if let cull { badge(cull.decision.rawValue.uppercased(), color: cullColor(cull.decision)) }
                }
                .padding(6)
            }
            HStack {
                Text(displayLabel(for: asset))
                    .font(.caption)
                    .lineLimit(1)
                Spacer()
                if vm.recipesByAssetId[asset.id] != nil && vm.recipesByAssetId[asset.id] != .identity {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption2)
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                }
            }
        }
        .padding(8)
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
