import DarkLabTether
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
public final class TetherCompanionModel {
    public var statusText = "Starting listener..."
    public var isConnected = false
    public var isBlackout = false
    public var settings = CameraSettings()
    public var capabilities = CameraCapabilities.iPhone16ProMock
    public var telemetry = TetherTelemetry()
    public var enteredPIN = ""
    public var manualHost = ""
    public var manualPort = ""
    public var showQRScanner = false
    public var expectedPIN: String?

    private let server = TetherServer()
    private let directChannel = TetherConnectionChannel()
    private var usingDirectChannel = false
    private let camera = CameraEngine()
    private let motion = MotionLevelProvider()
    private var hasStarted = false

    private var activeChannel: TetherConnectionChannel {
        usingDirectChannel ? directChannel : server.channel
    }

    public init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        wireCallbacks()
    }

    public func start() {
        guard !hasStarted else { return }
        hasStarted = true
        capabilities = CameraCapabilitiesBuilder.build()
        settings = CameraSettingsValidator.validated(settings, against: capabilities)
        camera.configure(capabilities: capabilities)
        motion.start()
        startBonjourServer()
    }

    public func handleSceneActive() {
        guard hasStarted else { return }
        camera.resumeAfterQRScan()
        if !isConnected && !usingDirectChannel {
            startBonjourServer()
        }
    }

    public func beginQRScan() {
        camera.pauseForQRScan()
        showQRScanner = true
    }

    public func endQRScan() {
        showQRScanner = false
        camera.resumeAfterQRScan()
    }

    public func applyQRCode(_ code: String) {
        guard let token = PairingToken.parse(qrString: code) else {
            statusText = "Invalid DarkLab QR code"
            return
        }
        expectedPIN = token.pin6
        enteredPIN = token.pin6
        if let ip = token.ipAddress, let port = token.port {
            manualHost = ip
            manualPort = String(port)
            connectDirect(host: ip, port: port, pin: token.pin6)
        } else {
            statusText = "QR paired (PIN \(token.pin6)) — waiting on Bonjour"
        }
    }

    public func connectManually() {
        let trimmedHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty,
              let port = UInt16(manualPort.trimmingCharacters(in: .whitespacesAndNewlines)),
              enteredPIN.count == 6 else {
            statusText = "Enter Mac IP, Port, and 6-digit PIN"
            return
        }
        connectDirect(host: trimmedHost, port: port, pin: enteredPIN)
    }

    private func connectDirect(host: String, port: UInt16, pin: String) {
        usingDirectChannel = true
        expectedPIN = pin
        enteredPIN = pin
        statusText = "Connecting to \(host):\(port)..."
        directChannel.connect(host: host, port: port)
    }

    private func startBonjourServer() {
        do {
            try server.start(serviceName: UIDevice.current.name)
        } catch {
            statusText = "Network error: \(error.localizedDescription)"
        }
    }

    private func wireCallbacks() {
        server.onListenerStateChanged = { [weak self] state, port in
            Task { @MainActor in
                guard let self, !self.isConnected else { return }
                let portLabel = port.map { ":\($0)" } ?? ""
                self.statusText = "Bonjour \(state)\(portLabel) (\(UIDevice.current.name))"
            }
        }
        directChannel.onStateChanged = { [weak self] connected, errorMessage in
            Task { @MainActor in
                guard let self else { return }
                if connected {
                    self.isConnected = true
                    self.statusText = "Connected to DarkLab Mac — verifying PIN..."
                    self.directChannel.sendControl(.hello(deviceName: UIDevice.current.name, protocolVersion: 1))
                    self.directChannel.sendControl(.pairVerify(pin6: self.enteredPIN))
                    self.directChannel.sendControl(.capabilities(self.capabilities))
                } else {
                    self.isConnected = false
                    self.usingDirectChannel = false
                    if let errorMessage {
                        self.statusText = "Connection closed: \(errorMessage)"
                    }
                }
            }
        }
        directChannel.onPacket = { [weak self] packet in
            Task { @MainActor in await self?.handlePacket(packet) }
        }
        camera.onPreviewJPEG = { [weak self] jpeg in
            Task { @MainActor in
                self?.activeChannel.send(TetherPacket(kind: .liveFrameJPEG, payload: jpeg))
            }
        }
        camera.onCapabilitiesUpdated = { [weak self] updated in
            Task { @MainActor in
                guard let self else { return }
                self.capabilities = updated
                self.settings = CameraSettingsValidator.validated(self.settings, against: updated)
                if self.isConnected {
                    self.activeChannel.sendControl(.capabilities(updated))
                }
            }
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
                self.activeChannel.sendControl(.telemetry(self.telemetry))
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
                self.usingDirectChannel = false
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
                activeChannel.sendControl(.pairRejected(reason: "PIN mismatch"))
            } else {
                activeChannel.sendControl(.pairAccepted(deviceName: UIDevice.current.name))
                activeChannel.sendControl(.capabilities(capabilities))
            }
        case .pairAccepted(let macName):
            isConnected = true
            statusText = "Paired with \(macName)"
        case .pairRejected(let reason):
            isConnected = false
            statusText = "Pairing rejected: \(reason)"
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
                    self.activeChannel.send(TetherPacket(kind: .captureReviewJPEG, payload: reviewJPEG))
                }
                let ext = self.settings.format.isRawFormat ? "DNG" : (self.settings.format == .jpeg ? "JPG" : "HEIC")
                var savedId: String?
                if req.saveTarget == .iPhoneApplePhotos {
                    savedId = try? await PhotosSaveService.saveCapturedAsset(data: fullData, fileExtension: ext, albumName: req.albumName)
                } else if req.sendFullFile {
                    self.activeChannel.send(TetherPacket(kind: .captureFullAsset, payload: fullData))
                }
                let res = TetherCaptureResult(
                    requestId: req.requestId,
                    filename: "DarkLab_\(Int(Date().timeIntervalSince1970)).\(ext)",
                    format: self.settings.format,
                    megapixels: self.settings.resolution.rawValue,
                    savedToPhonePhotos: savedId != nil,
                    phoneAssetLocalId: savedId
                )
                self.activeChannel.sendControl(.captureResult(res))
            }
        }
    }
}
