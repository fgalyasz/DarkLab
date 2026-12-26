import DarkLabTether
import SwiftUI

public struct TetherPairingSheet: View {
    @Bindable var tetherVM: TetherViewModel
    @Environment(\.dismiss) private var dismiss

    public init(tetherVM: TetherViewModel) {
        self.tetherVM = tetherVM
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Connect iPhone Camera").font(.title3.bold())
                Spacer()
                Button("Refresh") { tetherVM.startDiscovery() }
                Button("Done") { dismiss() }
            }

            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 8) {
                    if let qr = tetherVM.qrCodeCGImage() {
                        Image(decorative: qr, scale: 1.0)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 140, height: 140)
                            .padding(8)
                            .background(.white, in: RoundedRectangle(cornerRadius: 10))
                    }
                    Text("PIN: \(tetherVM.pairingToken.pin6)")
                        .font(.headline.monospaced())
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                    if let ip = tetherVM.pairingToken.ipAddress, let port = tetherVM.pairingToken.port {
                        Text("\(ip):\(port)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Text("Scan QR with iPhone Camera or DarkLab Tether iOS")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("DarkLab iOS Companion (Full ProRAW / 48MP / Portrait)").font(.caption.bold()).foregroundStyle(.secondary)
                    if tetherVM.discoveredPeers.isEmpty {
                        Text("No iOS companion found yet on USB-C or Wi-Fi.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(tetherVM.discoveredPeers) { peer in
                            Button {
                                tetherVM.connectToPeer(peer)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "iphone")
                                    Text(peer.name)
                                    Spacer()
                                    Text(peer.interfaceHint).font(.caption2).foregroundStyle(.secondary)
                                }
                                .padding(8)
                                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()
                    Text("Preview Fallback & Simulator").font(.caption.bold()).foregroundStyle(.secondary)
                    ForEach(tetherVM.continuityDevices) { dev in
                        Button {
                            tetherVM.startContinuityFallback(deviceId: dev.id)
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: "video")
                                Text("Continuity / Camera: \(dev.name)")
                                Spacer()
                            }
                            .padding(6)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        tetherVM.startMockProCamera()
                        dismiss()
                    } label: {
                        Label("Launch Mock iPhone 16 Pro (Demo)", systemImage: "camera.aperture")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.83, green: 0.64, blue: 0.35))
                }
            }
        }
        .padding(20)
        .frame(width: 620)
        .onAppear { tetherVM.startDiscovery() }
    }
}
