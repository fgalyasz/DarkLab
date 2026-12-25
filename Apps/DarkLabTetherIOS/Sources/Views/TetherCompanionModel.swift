import DarkLabTether
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
public final class TetherCompanionModel {
    public var statusText = "Waiting for DarkLab Mac..."
    public var isConnected = false
    public var isBlackout = false
    public var settings = CameraSettings()
    public var capabilities = CameraCapabilities.iPhone16ProMock
    public var telemetry = TetherTelemetry()
    public var enteredPIN = ""
    public var showQRScanner = false
    public var expectedPIN: String?

    private let server = TetherServer()
    private let camera = CameraEngine()
    private let motion = MotionLevelProvider()

    public init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        wireCallbacks()
    }

    public func start() {
        capabilities = CameraCapabilitiesBuilder.build()
        settings = CameraSettingsValidator.validated(settings, against: capabilities)
        camera.configure(capabilities: capabilities)
        motion.start()
        do {
            try server.start(serviceName: UIDevice.current.name)
            statusText = "Advertising as \(UIDevice.current.name)"
        } catch {
            statusText = "Network error: \(error.localizedDescription)"
        }
    }

    public func applyQRCode(_ code: String) {
        guard let token = PairingToken.parse(qrString: code) else {
            statusText = "Invalid DarkLab QR code"
            return
        }
        expectedPIN = token.pin6
        enteredPIN = token.pin6
        statusText = "QR paired — PIN \(token.pin6)"
    }

    private func wireCallbacks() {
        camera.onPreviewJPEG = { [weak self] jpeg in
            self?.server.channel.send(TetherPacket(kind: .liveFrameJPEG, payload: jpeg))
        }
        camera.onLiveExposureSample = { [weak self] shutter, iso, aperture, offset, lensPos in
            Task { @MainActor in
                guard let self else { return }
                self.telemetry = TetherTelemetry(
                    liveShutterSeconds: shutter,
                    liveISO: iso,
                    physicalAperture: aperture,
                    exposureOffsetEV: offset,
                    lensPosition: lensPos,
                    rollDegrees: self.telemetry.rollDegrees,
                    pitchDegrees: self.telemetry.pitchDegrees,
                    batteryLevel: Double(max(UIDevice.current.batteryLevel, 0)),
                    thermalState: MotionLevelProvider.thermalStateName(),
                    availableStorageMB: MotionLevelProvider.freeStorageMB(),
                    isBlackoutActive: self.isBlackout,
                    portraitDepthActive: self.settings.portrait.isEnabled
                )
                self.server.channel.sendControl(.telemetry(self.telemetry))
            }
        }
        motion.onAttitude = { [weak self] roll, pitch in
            Task { @MainActor in
                guard let self else { return }
                self.telemetry = TetherTelemetry(
                    liveShutterSeconds: self.telemetry.liveShutterSeconds,
                    liveISO: self.telemetry.liveISO,
                    physicalAperture: self.telemetry.physicalAperture,
                    exposureOffsetEV: self.telemetry.exposureOffsetEV,
                    lensPosition: self.telemetry.lensPosition,
                    rollDegrees: roll,
                    pitchDegrees: pitch,
                    batteryLevel: self.telemetry.batteryLevel,
                    thermalState: self.telemetry.thermalState,
                    availableStorageMB: self.telemetry.availableStorageMB,
                    isBlackoutActive: self.isBlackout,
                    portraitDepthActive: self.settings.portrait.isEnabled
                )
            }
        }
        server.onClientConnected = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.isConnected = true
                self.statusText = "Connected to DarkLab Mac"
                self.server.channel.sendControl(.capabilities(self.capabilities))
            }
        }
        server.channel.onPacket = { [weak self] packet in
            Task { @MainActor in await self?.handlePacket(packet) }
        }
    }

    private func handlePacket(_ packet: TetherPacket) async {
        guard packet.kind == .controlJSON,
              let msg = try? JSONDecoder().decode(TetherControlMessage.self, from: packet.payload) else { return }
        switch msg {
        case .pairVerify(let pin):
            if let expectedPIN, expectedPIN != pin {
                server.channel.sendControl(.pairRejected(reason: "PIN mismatch"))
            } else {
                server.channel.sendControl(.pairAccepted(deviceName: UIDevice.current.name))
                server.channel.sendControl(.capabilities(capabilities))
            }
        case .updateSettings(let next):
            settings = CameraSettingsValidator.validated(next, against: capabilities)
            camera.apply(settings: settings)
        case .focusCommand(let cmd):
            camera.applyFocus(cmd)
        case .setBlackout(let active):
            isBlackout = active
        case .captureRequest(let req):
            await performCapture(req)
        default:
            break
        }
    }

    private func performCapture(_ req: TetherCaptureRequest) async {
        camera.capturePhoto { [weak self] fullData, reviewJPEG, _ in
            Task { @MainActor in
                guard let self, let fullData else { return }
                if let reviewJPEG {
                    self.server.channel.send(TetherPacket(kind: .captureReviewJPEG, payload: reviewJPEG))
                }
                let ext = self.settings.format.isRawFormat ? "DNG" : (self.settings.format == .jpeg ? "JPG" : "HEIC")
                var savedId: String?
                if req.saveTarget == .iPhoneApplePhotos {
                    savedId = try? await PhotosSaveService.saveCapturedAsset(data: fullData, fileExtension: ext, albumName: req.albumName)
                } else if req.sendFullFile {
                    self.server.channel.send(TetherPacket(kind: .captureFullAsset, payload: fullData))
                }
                let res = TetherCaptureResult(
                    requestId: req.requestId,
                    filename: "DarkLab_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    format: self.settings.format,
                    megapixels: self.settings.resolution.rawValue,
                    savedToPhonePhotos: savedId != nil,
                    phoneAssetLocalId: savedId
                )
                self.server.channel.sendControl(.captureResult(res))
            }
        }
    }
}
