import AppKit
import DarkLabAI
import SwiftUI

public struct ModelPacksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var installedIds: Set<String> = []
    @State private var statusMessage: String?
    private let manager = ModelPackManager()

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("On-Device CoreML AI Model Packs").font(.headline)
            Text("Models run 100% locally on Apple Neural Engine (ANE) for Super Resolution.")
                .font(.caption)
                .foregroundStyle(.secondary)

            List(ModelPackCatalog.available) { pack in
                let isInstalled = installedIds.contains(pack.id)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.name).font(.subheadline.bold())
                        Text("v\(pack.version) • \(pack.sizeMB) MB • SHA256 \(pack.sha256.prefix(12))…")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isInstalled {
                        Text("Installed").font(.caption.bold()).foregroundStyle(.green)
                        Button("Remove") { removePack(pack.id) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    } else {
                        Button("Import .mlpackage…") { importPack(pack) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }
            }
            .frame(height: 150)

            if let statusMessage {
                Text(statusMessage).font(.caption).foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear { refreshInstalled() }
    }

    private func refreshInstalled() {
        installedIds = Set(ModelPackCatalog.available.filter { manager.isInstalled($0.id) }.map(\.id))
    }

    private func importPack(_ pack: ModelPackDescriptor) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try manager.install(pack: pack, from: url)
            statusMessage = "Installed \(pack.name)"
            refreshInstalled()
        } catch {
            statusMessage = "Verification failed: \(error)"
        }
    }

    private func removePack(_ id: String) {
        try? manager.remove(id)
        refreshInstalled()
    }
}
