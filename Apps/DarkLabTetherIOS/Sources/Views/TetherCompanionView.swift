import DarkLabTether
import SwiftUI

public struct TetherCompanionView: View {
    @Bindable var model: TetherCompanionModel

    public init(model: TetherCompanionModel) {
        self.model = model
    }

    public var body: some View {
        ZStack {
            if model.isBlackout {
                Color.black
                    .ignoresSafeArea()
                    .onTapGesture(count: 2) { model.isBlackout = false }
                    .overlay(alignment: .bottom) {
                        HStack(spacing: 8) {
                            Circle().fill(Color.red).frame(width: 6, height: 6)
                            Text("BLACKOUT · Double-tap to wake")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.white.opacity(0.35))
                        }
                        .padding(.bottom, 24)
                    }
            } else {
                normalCompanionUI
            }
        }
        .sheet(isPresented: $model.showQRScanner, onDismiss: { model.endQRScan() }) {
            QRScannerView { code in
                model.endQRScan()
                model.applyQRCode(code)
            }
        }
    }

    private var normalCompanionUI: some View {
        VStack(spacing: 16) {
            HStack {
                Circle()
                    .fill(model.isConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text("DarkLab Tether Companion")
                    .font(.title3.bold())
                Spacer()
                Button("Blackout") { model.isBlackout = true }
                    .buttonStyle(.bordered)
            }

            Text(model.statusText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 12) {
                HStack {
                    Text(model.settings.exposureMode.shortCode)
                        .font(.title2.monospaced().bold())
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                    Spacer()
                    Text(ShutterStopTable.format(model.telemetry.liveShutterSeconds))
                        .font(.title3.monospaced().bold())
                    Text(ApertureStopTable.format(model.settings.portrait.isEnabled ? model.settings.portrait.simulatedAperture : model.telemetry.physicalAperture))
                        .font(.title3.monospaced().bold())
                    Text(ISOStopTable.format(model.telemetry.liveISO))
                        .font(.title3.monospaced().bold())
                }
                HStack {
                    Text("\(model.settings.format.displayName) · \(model.settings.resolution.label)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if model.settings.portrait.isEnabled {
                        Text("PORTRAIT DEPTH")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.25), in: Capsule())
                    }
                }
            }
            .padding(16)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))

            Button {
                model.beginQRScan()
            } label: {
                Label("Scan Mac QR", systemImage: "qrcode.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.83, green: 0.64, blue: 0.35))

            VStack(alignment: .leading, spacing: 8) {
                Text("Direct Connect (if Bonjour is blocked)").font(.caption.bold()).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("Mac IP", text: $model.manualHost)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Port", text: $model.manualPort)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 72)
                    TextField("PIN", text: $model.enteredPIN)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 78)
                    Button("Go") { model.connectManually() }
                        .buttonStyle(.bordered)
                }
            }
            .padding(12)
            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))

            Spacer()

            HStack {
                Text("Battery \(Int(model.telemetry.batteryLevel * 100))%")
                Spacer()
                Text("Thermal: \(model.telemetry.thermalState)")
                Spacer()
                Text("\(model.telemetry.availableStorageMB / 1024) GB free")
            }
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10).ignoresSafeArea())
    }
}
