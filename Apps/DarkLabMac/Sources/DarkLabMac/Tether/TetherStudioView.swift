import DarkLabPhotos
import DarkLabTether
import SwiftUI

public struct TetherStudioView: View {
    @Bindable var studioVM: StudioViewModel
    @Bindable var tetherVM: TetherViewModel

    public init(studioVM: StudioViewModel, tetherVM: TetherViewModel) {
        self.studioVM = studioVM
        self.tetherVM = tetherVM
    }

    public var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                if let banner = tetherVM.statusText {
                    HStack {
                        Text(banner).font(.caption)
                        Spacer()
                        Button("Dismiss") { tetherVM.statusText = nil }
                            .buttonStyle(.borderless)
                            .font(.caption)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.16))
                }
                TetherCanvasView(
                    previewCG: tetherVM.livePreviewCG,
                    settings: tetherVM.settings,
                    capabilities: tetherVM.capabilities,
                    telemetry: tetherVM.telemetry,
                    histogram: tetherVM.histogram,
                    focusPoint: tetherVM.focusPoint,
                    exposurePoint: tetherVM.exposurePoint,
                    detectedEyes: tetherVM.detectedEyes,
                    showLoupe: tetherVM.showLoupe,
                    loupeScale: tetherVM.loupeScale,
                    focusPeaking: tetherVM.focusPeaking,
                    peakingColor: tetherVM.peakingColor,
                    zebraHighlights: tetherVM.zebraHighlights,
                    gridKind: tetherVM.gridKind,
                    countdownSeconds: tetherVM.countdownSeconds,
                    isContinuityFallback: tetherVM.sourceKind == .continuityFallback,
                    onTapFocus: { pt, shift in
                        tetherVM.handleCanvasTap(at: pt, isExposureOnly: shift)
                    }
                )
                Divider()
                tetherFilmstrip
            }
            .frame(minWidth: 0, maxWidth: .infinity)
            .clipped()
            Divider()
            TetherInspectorView(tetherVM: tetherVM)
        }
        .sheet(isPresented: $tetherVM.showPairingSheet) {
            TetherPairingSheet(tetherVM: tetherVM)
        }
        .onAppear {
            if tetherVM.sourceKind == .disconnected {
                tetherVM.startDiscovery()
            }
        }
    }

    private var tetherFilmstrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                if tetherVM.capturedShots.isEmpty {
                    Text("Captured shots appear here for instant review & 1-click Develop")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                }
                ForEach(tetherVM.capturedShots) { shot in
                    Button {
                        Task { await openInDevelop(shot) }
                    } label: {
                        HStack(spacing: 6) {
                            if let cg = shot.reviewCG {
                                Image(decorative: cg, scale: 1.0)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 56, height: 42)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(shot.filename).font(.caption2.bold()).lineLimit(1)
                                Text("\(shot.format.displayName) · \(shot.megapixels)MP")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(4)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(height: 66)
        .background(Color(red: 0.10, green: 0.10, blue: 0.12))
    }

    private func openInDevelop(_ shot: TetherCapturedShot) async {
        let item = PhotoAssetItem(
            id: shot.linkedAssetId ?? shot.id,
            filename: shot.filename,
            creationDate: shot.capturedAt,
            modificationDate: shot.capturedAt,
            pixelWidth: 1440,
            pixelHeight: 1080,
            isFavorite: false,
            isProRAW: shot.format.isRawFormat,
            isHEIC: shot.format == .heif,
            isLivePhoto: false,
            isInCloud: false,
            hasDarkLabEdits: false,
            localURL: shot.linkedAssetId?.hasPrefix("mock-") == false && shot.linkedAssetId != nil ? nil : shot.reviewURL
        )
        if !studioVM.assets.contains(where: { $0.id == item.id }) {
            studioVM.assets.insert(item, at: 0)
        }
        await studioVM.openAsset(item, enterDevelop: true)
    }
}
