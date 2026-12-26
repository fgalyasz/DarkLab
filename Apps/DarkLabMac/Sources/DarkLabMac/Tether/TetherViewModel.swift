import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import DarkLabPhotos
import DarkLabRender
import DarkLabTether
import Foundation
import Observation

public enum TetherSourceKind: String, Sendable, Equatable {
    case disconnected
    case companion
    case continuityFallback
    case mockSimulator
}

public struct TetherCapturedShot: Sendable, Identifiable, Equatable {
    public let id: String
    public let filename: String
    public let format: CaptureFormat
    public let megapixels: Int
    public let reviewURL: URL
    public let reviewCG: CGImage?
    public let linkedAssetId: String?
    public let capturedAt: Date

    public init(
        id: String,
        filename: String,
        format: CaptureFormat,
        megapixels: Int,
        reviewURL: URL,
        reviewCG: CGImage?,
        linkedAssetId: String? = nil,
        capturedAt: Date = Date()
    ) {
        self.id = id
        self.filename = filename
        self.format = format
        self.megapixels = megapixels
        self.reviewURL = reviewURL
        self.reviewCG = reviewCG
        self.linkedAssetId = linkedAssetId
        self.capturedAt = capturedAt
    }
}

@MainActor
@Observable
public final class TetherViewModel {
    public var sourceKind: TetherSourceKind = .disconnected
    public var connectionState: TetherConnectionState = .idle
    public var discoveredPeers: [TetherPeerEndpoint] = []
    public var continuityDevices: [ContinuityDeviceInfo] = []
    public var pairingToken: PairingToken = .generate(serviceName: Host.current().localizedName ?? "DarkLab Mac")
    public var showPairingSheet = false

    public var capabilities: CameraCapabilities = .iPhone16ProMock
    public var settings: CameraSettings = CameraSettings()
    public var telemetry: TetherTelemetry = TetherTelemetry()

    public var livePreviewCG: CGImage?
    public var histogram: RGBHistogram = .empty
    public var focusPoint = NormalizedPoint(x: 0.5, y: 0.45)
    public var exposurePoint: NormalizedPoint?
    public var detectedEyes: [NormalizedPoint] = []
    public var lockAF = false
    public var lockAE = false

    public var showLoupe = false
    public var loupeScale: Double = 2.0
    public var focusPeaking = false
    public var peakingColor: FocusPeakingColor = .red
    public var zebraHighlights = false
    public var gridKind: TetherGridKind = .thirds
    public var triggerMode: TriggerMode = .single
    public var countdownSeconds: Int?
    public var isBlackout = false
    public var statusText: String?

    public var capturedShots: [TetherCapturedShot] = []

    private let browser = TetherBrowser()
    private let channel = TetherConnectionChannel()
    private let hostServer = TetherServer()
    private let continuity = ContinuityCameraSource()
    private let mockCamera = MockTetherCamera()
    private let libraryMonitor = PhotoLibraryChangeMonitor()

    private var usingIncomingHostChannel = false
    private var frameCounter = 0
    private var histogramTask: Task<Void, Never>?
    private var captureTask: Task<Void, Never>?

    private var activeCompanionChannel: TetherConnectionChannel {
        usingIncomingHostChannel ? hostServer.channel : channel
    }

    public init() {
        wireCallbacks()
    }

    public func startDiscovery() {
        connectionState = TetherSessionStateMachine.transition(from: connectionState, event: .startDiscovery)
        continuityDevices = ContinuityCameraSource.availableDevices()
        browser.start()
        try? hostServer.startDirectTCPOnly()
        libraryMonitor.start()
    }

    public func stopAll() {
        captureTask?.cancel()
        browser.stop()
        channel.disconnect()
        hostServer.stop()
        continuity.stop()
        mockCamera.stop()
        libraryMonitor.stop()
        usingIncomingHostChannel = false
        sourceKind = .disconnected
        connectionState = .idle
    }

    public func connectToPeer(_ peer: TetherPeerEndpoint) {
        continuity.stop()
        mockCamera.stop()
        usingIncomingHostChannel = false
        sourceKind = .companion
        connectionState = .pairing
        channel.connect(to: peer.endpoint)
    }

    public func startContinuityFallback(deviceId: String) {
        channel.disconnect()
        mockCamera.stop()
        sourceKind = .continuityFallback
        connectionState = .liveView
        statusText = "Continuity Camera preview active (ProRAW/48MP/Manual controls require DarkLab iOS Companion)."
        continuity.start(deviceId: deviceId)
    }

    public func startMockProCamera() {
        channel.disconnect()
        continuity.stop()
        sourceKind = .mockSimulator
        capabilities = mockCamera.capabilities
        settings = CameraSettingsValidator.validated(settings, against: capabilities)
        connectionState = .liveView
        statusText = "Mock iPhone 16 Pro connected — full ProRAW, Portrait f/1.4–f/16, and P/S/ISO/M controls active."
        mockCamera.apply(settings: settings)
        mockCamera.start()
    }

    public func updateSettings(_ mutate: (inout CameraSettings) -> Void) {
        var next = settings
        mutate(&next)
        settings = CameraSettingsValidator.validated(next, against: capabilities)
        switch sourceKind {
        case .companion:
            activeCompanionChannel.sendControl(.updateSettings(settings))
        case .mockSimulator:
            mockCamera.apply(settings: settings)
        case .continuityFallback, .disconnected:
            break
        }
    }

    public func stepEV(delta: Int) {
        updateSettings { $0.evBiasThirds = EVStepTable.clampThirds($0.evBiasThirds + delta) }
    }

    public func stepShutter(delta: Int) {
        updateSettings { s in
            s.shutterSeconds = ShutterStopTable.stepped(
                from: s.shutterSeconds,
                delta: delta,
                min: capabilities.minShutterSeconds,
                max: capabilities.maxShutterSeconds
            ).seconds
        }
    }

    public func stepISO(delta: Int) {
        updateSettings { s in
            s.iso = ISOStopTable.stepped(
                from: s.iso,
                delta: delta,
                min: capabilities.minISO,
                max: capabilities.maxISO
            )
        }
    }

    public func stepPortraitAperture(delta: Int) {
        updateSettings { s in
            s.portrait.simulatedAperture = ApertureStopTable.stepped(from: s.portrait.simulatedAperture, delta: delta)
        }
    }

    public func stepManualFocus(delta: Double) {
        updateSettings { s in
            s.focusMode = .manual
            s.manualFocusPosition = min(max(s.manualFocusPosition + delta, 0.0), 1.0)
        }
        sendFocusCommand(TetherFocusCommand(manualLensPosition: settings.manualFocusPosition))
    }

    public func handleCanvasTap(at point: NormalizedPoint, isExposureOnly: Bool) {
        if isExposureOnly {
            exposurePoint = point
            sendFocusCommand(TetherFocusCommand(exposurePoint: point, lockAF: lockAF, lockAE: lockAE))
        } else {
            focusPoint = point
            sendFocusCommand(TetherFocusCommand(focusPoint: point, exposurePoint: exposurePoint, lockAF: lockAF, lockAE: lockAE))
        }
    }

    public func triggerEyeAF() {
        guard let cg = livePreviewCG else { return }
        let eyes = EyeFocusDetector.detectEyes(in: cg)
        detectedEyes = eyes
        guard let first = eyes.first else {
            statusText = "No eye detected in current frame."
            return
        }
        focusPoint = first
        sendFocusCommand(TetherFocusCommand(focusPoint: first, exposurePoint: exposurePoint, lockAF: lockAF, lockAE: lockAE))
        statusText = "Eye AF locked on detected eye."
    }

    public func toggleBlackout() {
        isBlackout.toggle()
        if sourceKind == .companion {
            activeCompanionChannel.sendControl(.setBlackout(isBlackout))
        } else if sourceKind == .mockSimulator {
            mockCamera.setBlackout(isBlackout)
        }
    }

    public func triggerCapture() {
        captureTask?.cancel()
        captureTask = Task {
            switch triggerMode {
            case .single:
                await executeSingleCapture(aebStepEV: 0)
            case .timer3s:
                await runCountdown(seconds: 3)
                await executeSingleCapture(aebStepEV: 0)
            case .timer10s:
                await runCountdown(seconds: 10)
                await executeSingleCapture(aebStepEV: 0)
            case .aeb3Bracket:
                for step in [-1.0, 0.0, 1.0] {
                    guard !Task.isCancelled else { return }
                    await executeSingleCapture(aebStepEV: step)
                }
            case .intervalometer:
                for _ in 0..<3 {
                    guard !Task.isCancelled else { return }
                    await executeSingleCapture(aebStepEV: 0)
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    public func qrCodeCGImage() -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(pairingToken.qrPayload.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 7, y: 7)) else { return nil }
        return MetalKernelLibrary.shared.ciContext.createCGImage(out, from: out.extent)
    }

    private func runCountdown(seconds: Int) async {
        for remaining in stride(from: seconds, through: 1, by: -1) {
            countdownSeconds = remaining
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { break }
        }
        countdownSeconds = nil
    }

    private func executeSingleCapture(aebStepEV: Double) async {
        let request = TetherCaptureRequest(
            triggerMode: triggerMode,
            aebStepEV: aebStepEV,
            saveTarget: settings.saveTarget,
            albumName: settings.albumName,
            sendFullFile: settings.saveTarget == .macApplePhotosDirect
        )
        switch sourceKind {
        case .companion:
            activeCompanionChannel.sendControl(.captureRequest(request))
        case .mockSimulator:
            let (result, jpeg) = mockCamera.capture(request: request)
            await recordCapture(result: result, imageData: jpeg, isFullMacSave: request.saveTarget == .macApplePhotosDirect)
        case .continuityFallback:
            if let cg = livePreviewCG,
               let jpeg = try? PrintExporter.renderData(CIImage(cgImage: cg), recipe: .identity, format: .jpeg, quality: 0.92) {
                let res = TetherCaptureResult(requestId: request.requestId, filename: "Continuity_\(Int(Date().timeIntervalSince1970)).jpg", format: .jpeg, megapixels: 2, savedToPhonePhotos: false)
                await recordCapture(result: res, imageData: jpeg, isFullMacSave: true)
            }
        case .disconnected:
            statusText = "Connect a camera before shooting."
        }
    }

    private func sendFocusCommand(_ cmd: TetherFocusCommand) {
        if sourceKind == .companion {
            activeCompanionChannel.sendControl(.focusCommand(cmd))
        } else if sourceKind == .mockSimulator {
            mockCamera.applyFocus(cmd)
        }
    }

    private func wireCallbacks() {
        browser.onPeersChanged = { [weak self] peers in
            Task { @MainActor in self?.discoveredPeers = peers }
        }
        hostServer.onListenerStateChanged = { [weak self] _, port in
            Task { @MainActor in
                guard let self, let port else { return }
                self.pairingToken = self.pairingToken.withEndpoint(
                    ipAddress: LocalIPv4Resolver.primaryLANAddress(),
                    port: port
                )
            }
        }
        hostServer.onClientConnected = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.continuity.stop()
                self.mockCamera.stop()
                self.usingIncomingHostChannel = true
                self.sourceKind = .companion
                self.connectionState = .pairing
                self.showPairingSheet = false
            }
        }
        hostServer.channel.onPacket = { [weak self] packet in
            Task { @MainActor in await self?.handlePacket(packet) }
        }
        channel.onStateChanged = { [weak self] connected, errorMessage in
            Task { @MainActor in
                guard let self else { return }
                if connected {
                    self.channel.sendControl(.hello(deviceName: Host.current().localizedName ?? "DarkLab Mac", protocolVersion: 1))
                    self.channel.sendControl(.pairVerify(pin6: self.pairingToken.pin6))
                } else {
                    self.connectionState = .error(errorMessage ?? "Disconnected")
                }
            }
        }
        channel.onPacket = { [weak self] packet in
            Task { @MainActor in await self?.handlePacket(packet) }
        }
        continuity.onFrame = { [weak self] cg in
            Task { @MainActor in self?.ingestLiveFrame(cg) }
        }
        mockCamera.onFrame = { [weak self] cg in
            Task { @MainActor in self?.ingestLiveFrame(cg) }
        }
        mockCamera.onTelemetry = { [weak self] tel in
            Task { @MainActor in self?.telemetry = tel }
        }
        libraryMonitor.onRecentAssetInserted = { [weak self] item in
            Task { @MainActor in self?.linkSyncedAsset(item) }
        }
    }

    private func handlePacket(_ packet: TetherPacket) async {
        switch packet.kind {
        case .controlJSON:
            guard let msg = try? JSONDecoder().decode(TetherControlMessage.self, from: packet.payload) else { return }
            handleControlMessage(msg)
        case .liveFrameJPEG:
            if let ci = CIImage(data: packet.payload),
               let cg = MetalKernelLibrary.shared.ciContext.createCGImage(ci, from: ci.extent) {
                ingestLiveFrame(cg)
            }
        case .captureReviewJPEG:
            let res = TetherCaptureResult(requestId: UUID().uuidString, filename: "Tether_\(Int(Date().timeIntervalSince1970)).jpg", format: settings.format, megapixels: settings.resolution.rawValue, savedToPhonePhotos: settings.saveTarget == .iPhoneApplePhotos)
            await recordCapture(result: res, imageData: packet.payload, isFullMacSave: false)
        case .captureFullAsset:
            let res = TetherCaptureResult(requestId: UUID().uuidString, filename: "Tether_\(Int(Date().timeIntervalSince1970)).jpg", format: settings.format, megapixels: settings.resolution.rawValue, savedToPhonePhotos: false)
            await recordCapture(result: res, imageData: packet.payload, isFullMacSave: settings.saveTarget == .macApplePhotosDirect)
        }
    }

    private func handleControlMessage(_ msg: TetherControlMessage) {
        switch msg {
        case .hello(let name, _):
            statusText = "Connected to \(name)"
        case .pairVerify(let pin):
            if pairingToken.matches(candidatePIN: pin) {
                connectionState = .connected
                activeCompanionChannel.sendControl(.pairAccepted(deviceName: Host.current().localizedName ?? "DarkLab Mac"))
                statusText = "Paired via direct QR/PIN"
            } else {
                activeCompanionChannel.sendControl(.pairRejected(reason: "Invalid PIN"))
            }
        case .pairAccepted(let name):
            connectionState = .connected
            statusText = "Paired with \(name)"
        case .pairRejected(let reason):
            connectionState = .error(reason)
            statusText = "Pairing rejected: \(reason)"
        case .capabilities(let caps):
            capabilities = caps
            settings = CameraSettingsValidator.validated(settings, against: caps)
            activeCompanionChannel.sendControl(.updateSettings(settings))
        case .telemetry(let tel):
            telemetry = tel
        case .captureResult(let res):
            statusText = res.savedToPhonePhotos ? "Saved \(res.filename) to iPhone Apple Photos" : "Captured \(res.filename)"
        default:
            break
        }
    }

    private func ingestLiveFrame(_ cg: CGImage) {
        livePreviewCG = cg
        if connectionState == .connected || connectionState == .pairing {
            connectionState = .liveView
        }
        frameCounter &+= 1
        if frameCounter % 5 == 0 {
            histogramTask?.cancel()
            histogramTask = Task.detached(priority: .utility) {
                let h = HistogramCalculator.compute(CIImage(cgImage: cg))
                await MainActor.run { self.histogram = h }
            }
        }
    }

    private func recordCapture(result: TetherCaptureResult, imageData: Data, isFullMacSave: Bool) async {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DarkLabTetherReview", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(result.filename.replacingOccurrences(of: "/", with: "_"))
        try? imageData.write(to: url)
        let cg = CIImage(data: imageData).flatMap { MetalKernelLibrary.shared.ciContext.createCGImage($0, from: $0.extent) }

        var linkedId = result.phoneAssetLocalId
        if isFullMacSave {
            linkedId = try? await PhotoLibraryAssetSaver.saveImageData(imageData, fileExtension: "jpg", albumName: settings.albumName)
        }
        let shot = TetherCapturedShot(
            id: result.requestId,
            filename: result.filename,
            format: result.format,
            megapixels: result.megapixels,
            reviewURL: url,
            reviewCG: cg,
            linkedAssetId: linkedId
        )
        capturedShots.insert(shot, at: 0)
        statusText = isFullMacSave ? "Saved \(result.filename) to Mac Apple Photos" : "Saved \(result.filename) to iPhone Apple Photos (Quick Review ready)"
    }

    private func linkSyncedAsset(_ item: PhotoAssetItem) {
        guard let idx = capturedShots.firstIndex(where: { $0.linkedAssetId == nil || $0.linkedAssetId?.hasPrefix("mock-") == true }) else {
            return
        }
        let old = capturedShots[idx]
        capturedShots[idx] = TetherCapturedShot(
            id: old.id,
            filename: item.filename,
            format: old.format,
            megapixels: old.megapixels,
            reviewURL: old.reviewURL,
            reviewCG: old.reviewCG,
            linkedAssetId: item.id,
            capturedAt: old.capturedAt
        )
    }
}
