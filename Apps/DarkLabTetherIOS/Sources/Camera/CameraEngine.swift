import AVFoundation
import CoreImage
import DarkLabTether
import UIKit

public final class CameraEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, AVCaptureDataOutputSynchronizerDelegate, @unchecked Sendable {
    private let sessionQueue = DispatchQueue(label: "com.tenprintsoftware.darklab.ios.camera")
    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let depthOutput = AVCaptureDepthDataOutput()
    private var synchronizer: AVCaptureDataOutputSynchronizer?
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    private var activeDevice: AVCaptureDevice?
    private var currentSettings = CameraSettings()
    private var capabilities = CameraCapabilities.iPhone16ProMock
    private var inFlightFrame = false
    private var pendingCaptureCompletion: ((Data?, Data?, Bool) -> Void)?

    public var onPreviewJPEG: (@Sendable (Data) -> Void)?
    public var onLiveExposureSample: (@Sendable (Double, Double, Double, Double, Double) -> Void)?
    public var onCapabilitiesUpdated: (@Sendable (CameraCapabilities) -> Void)?

    public func configure(capabilities: CameraCapabilities) {
        self.capabilities = capabilities
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .authorized {
            sessionQueue.async { [weak self] in self?.setupSession() }
        } else if status == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard granted else { return }
                self?.sessionQueue.async { self?.setupSession() }
            }
        }
    }

    public func stop() {
        sessionQueue.async { [weak self] in
            self?.session.stopRunning()
        }
    }

    public func pauseForQRScan() {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    public func resumeAfterQRScan() {
        sessionQueue.async { [weak self] in
            guard let self, !self.session.isRunning, !self.session.inputs.isEmpty else { return }
            self.session.startRunning()
        }
    }

    public func apply(settings: CameraSettings) {
        let validated = CameraSettingsValidator.validated(settings, against: capabilities)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let lensChanged = validated.lensId != self.currentSettings.lensId
            let portraitChanged = validated.portrait.isEnabled != self.currentSettings.portrait.isEnabled
            self.currentSettings = validated
            if lensChanged || portraitChanged {
                self.switchLens(to: validated.lensId, portrait: validated.portrait.isEnabled)
            }
            self.applyDeviceControls(validated)
        }
    }

    public func applyFocus(_ cmd: TetherFocusCommand) {
        sessionQueue.async { [weak self] in
            guard let self, let dev = self.activeDevice else { return }
            do {
                try dev.lockForConfiguration()
                if let fp = cmd.focusPoint, dev.isFocusPointOfInterestSupported {
                    dev.focusPointOfInterest = fp.cgPoint
                    let targetFocus: AVCaptureDevice.FocusMode = cmd.lockAF ? .locked : .autoFocus
                    if dev.isFocusModeSupported(targetFocus) { dev.focusMode = targetFocus }
                }
                if let ep = cmd.exposurePoint, dev.isExposurePointOfInterestSupported {
                    dev.exposurePointOfInterest = ep.cgPoint
                    let targetExp: AVCaptureDevice.ExposureMode = cmd.lockAE ? .locked : .continuousAutoExposure
                    if dev.isExposureModeSupported(targetExp) { dev.exposureMode = targetExp }
                }
                if let lensPos = cmd.manualLensPosition, dev.isLockingFocusWithCustomLensPositionSupported {
                    dev.setFocusModeLocked(lensPosition: Float(lensPos))
                }
                dev.unlockForConfiguration()
            } catch {}
        }
    }

    public func capturePhoto(completion: @escaping @Sendable (Data?, Data?, Bool) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self else { completion(nil, nil, false); return }
            self.pendingCaptureCompletion = completion
            let settings = self.buildPhotoSettings()
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func setupSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let dev = resolveDevice(for: currentSettings.lensId, portrait: currentSettings.portrait.isEnabled),
           let input = try? AVCaptureDeviceInput(device: dev),
           session.canAddInput(input) {
            session.addInput(input)
            activeDevice = dev
        }
        reconfigureOutputsForCurrentMode()
        session.commitConfiguration()
        let updated = CameraCapabilitiesBuilder.build(attachedPhotoOutput: photoOutput)
        capabilities = updated
        onCapabilitiesUpdated?(updated)
        if !session.isRunning { session.startRunning() }
    }

    private func switchLens(to lensId: String, portrait: Bool) {
        guard let dev = resolveDevice(for: lensId, portrait: portrait),
              let input = try? AVCaptureDeviceInput(device: dev) else { return }
        session.beginConfiguration()
        for old in session.inputs { session.removeInput(old) }
        if session.canAddInput(input) {
            session.addInput(input)
            activeDevice = dev
        }
        reconfigureOutputsForCurrentMode()
        session.commitConfiguration()
    }

    private func reconfigureOutputsForCurrentMode() {
        synchronizer = nil
        if session.outputs.contains(depthOutput) { session.removeOutput(depthOutput) }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: sessionQueue)
        if !session.outputs.contains(videoOutput), session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        if let maxDims = activeDevice?.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int64($0.width) * Int64($0.height) < Int64($1.width) * Int64($1.height)
        }) {
            photoOutput.maxPhotoDimensions = maxDims
        }
        if currentSettings.portrait.isEnabled {
            if let dev = activeDevice, dev.activeDepthDataFormat == nil,
               let depthFmt = dev.activeFormat.supportedDepthDataFormats.first {
                try? dev.lockForConfiguration()
                dev.activeDepthDataFormat = depthFmt
                dev.unlockForConfiguration()
            }
            photoOutput.isAppleProRAWEnabled = false
            photoOutput.isDepthDataDeliveryEnabled = photoOutput.isDepthDataDeliverySupported
            photoOutput.isPortraitEffectsMatteDeliveryEnabled = photoOutput.isPortraitEffectsMatteDeliverySupported
            depthOutput.isFilteringEnabled = true
            if session.canAddOutput(depthOutput) {
                session.addOutput(depthOutput)
                if let conn = depthOutput.connection(with: .depthData) {
                    conn.isEnabled = true
                    let sync = AVCaptureDataOutputSynchronizer(dataOutputs: [videoOutput, depthOutput])
                    sync.setDelegate(self, queue: sessionQueue)
                    synchronizer = sync
                }
            }
        } else {
            photoOutput.isPortraitEffectsMatteDeliveryEnabled = false
            photoOutput.isDepthDataDeliveryEnabled = false
            photoOutput.isAppleProRAWEnabled = photoOutput.isAppleProRAWSupported
        }
        if let videoConn = videoOutput.connection(with: .video), videoConn.isVideoRotationAngleSupported(90) {
            videoConn.videoRotationAngle = 90
        }
    }

    private func resolveDevice(for lensId: String, portrait: Bool) -> AVCaptureDevice? {
        if portrait {
            if lensId == "front" {
                return AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
                    ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            }
            let types: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .back).devices.first
        }
        switch lensId {
        case "ultraWide":
            return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
        case "tele":
            return AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
        case "front":
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        default:
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
    }

    private func applyDeviceControls(_ settings: CameraSettings) {
        guard let dev = activeDevice else { return }
        do {
            try dev.lockForConfiguration()
            applyExposure(settings, on: dev)
            applyWhiteBalance(settings, on: dev)
            if dev.hasTorch {
                if settings.torchLevel > 0.02 {
                    try? dev.setTorchModeOn(level: Float(settings.torchLevel))
                } else {
                    dev.torchMode = .off
                }
            }
            dev.unlockForConfiguration()
        } catch {}
    }

    private func applyExposure(_ settings: CameraSettings, on dev: AVCaptureDevice) {
        if settings.exposureMode == .program || !dev.isExposureModeSupported(.custom) {
            if dev.isExposureModeSupported(.continuousAutoExposure) {
                dev.exposureMode = .continuousAutoExposure
            }
            let bias = Float(EVStepTable.evValue(forThirds: settings.evBiasThirds))
            let clamped = min(max(bias, dev.minExposureTargetBias), dev.maxExposureTargetBias)
            dev.setExposureTargetBias(clamped)
            return
        }
        let solution = ExposureSolver.solve(
            mode: settings.exposureMode,
            targetShutterSeconds: settings.shutterSeconds,
            targetISO: settings.iso,
            evBiasThirds: settings.evBiasThirds,
            autoISOCap: settings.autoISOCap,
            meteredShutterSeconds: dev.exposureDuration.seconds,
            meteredISO: Double(dev.iso),
            capabilities: capabilities
        )
        let rawDur = CMTime(seconds: solution.durationSeconds, preferredTimescale: 1_000_000_000)
        let durRange = CMTimeRange(start: dev.activeFormat.minExposureDuration, end: dev.activeFormat.maxExposureDuration)
        let dur = CMTimeClampToRange(rawDur, range: durRange)
        let iso = Float(min(max(solution.iso, Double(dev.activeFormat.minISO)), Double(dev.activeFormat.maxISO)))
        dev.setExposureModeCustom(duration: dur, iso: iso)
    }

    private func applyWhiteBalance(_ settings: CameraSettings, on dev: AVCaptureDevice) {
        if settings.whiteBalanceMode == .auto {
            if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                dev.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            return
        }
        guard dev.isWhiteBalanceModeSupported(.locked),
              dev.isLockingWhiteBalanceWithCustomDeviceGainsSupported else { return }
        let (kelvin, tint) = whiteBalanceTempTint(for: settings)
        let rawGains = dev.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: Float(kelvin), tint: Float(tint)))
        let maxGain = dev.maxWhiteBalanceGain
        let clamped = AVCaptureDevice.WhiteBalanceGains(
            redGain: min(max(rawGains.redGain, 1.0), maxGain),
            greenGain: min(max(rawGains.greenGain, 1.0), maxGain),
            blueGain: min(max(rawGains.blueGain, 1.0), maxGain)
        )
        dev.setWhiteBalanceModeLocked(with: clamped)
    }

    private func whiteBalanceTempTint(for settings: CameraSettings) -> (Int, Int) {
        switch settings.whiteBalanceMode {
        case .auto: return (5500, 0)
        case .daylight: return (5500, 0)
        case .cloudy: return (6500, 5)
        case .shade: return (7500, 5)
        case .tungsten: return (3200, 0)
        case .fluorescent: return (4200, -10)
        case .custom: return (settings.kelvin, settings.tint)
        }
    }

    private func targetPhotoDimensions() -> CMVideoDimensions? {
        guard let dev = activeDevice else { return nil }
        let maxAllowed = Int64(photoOutput.maxPhotoDimensions.width) * Int64(photoOutput.maxPhotoDimensions.height)
        let targetPixels = Int64(currentSettings.resolution.rawValue) * 1_000_000
        let valid = dev.activeFormat.supportedMaxPhotoDimensions.filter {
            maxAllowed == 0 || Int64($0.width) * Int64($0.height) <= maxAllowed
        }
        return valid.min {
            abs(Int64($0.width) * Int64($0.height) - targetPixels) < abs(Int64($1.width) * Int64($1.height) - targetPixels)
        }
    }

    private func buildPhotoSettings() -> AVCapturePhotoSettings {
        let wantsProRAW = !currentSettings.portrait.isEnabled && currentSettings.format.isRawFormat && photoOutput.isAppleProRAWEnabled
        let proRAWType = photoOutput.availableRawPhotoPixelFormatTypes.first { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }
        let rawType = proRAWType ?? photoOutput.availableRawPhotoPixelFormatTypes.first
        let settings: AVCapturePhotoSettings
        if wantsProRAW, let rawType {
            settings = AVCapturePhotoSettings(rawPixelFormatType: rawType, processedFormat: [AVVideoCodecKey: AVVideoCodecType.hevc])
        } else {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: currentSettings.format == .jpeg ? AVVideoCodecType.jpeg : AVVideoCodecType.hevc])
        }
        if let dims = targetPhotoDimensions() {
            settings.maxPhotoDimensions = dims
        }
        if currentSettings.portrait.isEnabled {
            settings.isDepthDataDeliveryEnabled = photoOutput.isDepthDataDeliveryEnabled
            settings.isPortraitEffectsMatteDeliveryEnabled = photoOutput.isPortraitEffectsMatteDeliveryEnabled
        }
        if let dev = activeDevice, dev.hasFlash {
            switch currentSettings.flashMode {
            case .auto: settings.flashMode = .auto
            case .on: settings.flashMode = .on
            case .off: settings.flashMode = .off
            }
        }
        return settings
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        emitFrame(sampleBuffer: sampleBuffer, depthData: nil)
    }

    public func dataOutputSynchronizer(_ synchronizer: AVCaptureDataOutputSynchronizer, didOutput synchronizedDataCollection: AVCaptureSynchronizedDataCollection) {
        guard let videoData = synchronizedDataCollection.synchronizedData(for: videoOutput) as? AVCaptureSynchronizedSampleBufferData,
              !videoData.sampleBufferWasDropped else { return }
        let depth = (synchronizedDataCollection.synchronizedData(for: depthOutput) as? AVCaptureSynchronizedDepthData)?.depthData
        emitFrame(sampleBuffer: videoData.sampleBuffer, depthData: depth)
    }

    private func emitFrame(sampleBuffer: CMSampleBuffer, depthData: AVDepthData?) {
        if let dev = activeDevice {
            onLiveExposureSample?(dev.exposureDuration.seconds, Double(dev.iso), Double(dev.lensAperture), Double(dev.exposureTargetOffset), Double(dev.lensPosition))
        }
        guard !inFlightFrame, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        inFlightFrame = true
        defer { inFlightFrame = false }
        var ci = CIImage(cvPixelBuffer: pb)
        if currentSettings.portrait.isEnabled, let depthData,
           let depthCI = CIImage(depthData: depthData) {
            ci = ci.applyingFilter("CIDepthBlurEffect", parameters: [
                kCIInputDisparityImageKey: depthCI,
                "inputAperture": Float(currentSettings.portrait.simulatedAperture)
            ])
        }
        let maxDim = max(ci.extent.width, ci.extent.height)
        if maxDim > 1080 {
            let s = 1080.0 / maxDim
            ci = ci.transformed(by: CGAffineTransform(scaleX: s, y: s))
        }
        if let cs = CGColorSpace(name: CGColorSpace.sRGB),
           let jpeg = ciContext.jpegRepresentation(of: ci, colorSpace: cs, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.65]) {
            onPreviewJPEG?(jpeg)
        }
    }

    public func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        let completion = pendingCaptureCompletion
        pendingCaptureCompletion = nil
        guard let data else {
            completion?(nil, nil, false)
            return
        }
        let review = makeReviewJPEG(from: data)
        completion?(data, review, currentSettings.portrait.isEnabled)
    }

    private func makeReviewJPEG(from data: Data) -> Data? {
        guard var ci = CIImage(data: data) else { return nil }
        let maxDim = max(ci.extent.width, ci.extent.height)
        if maxDim > 1600 {
            let s = 1600.0 / maxDim
            ci = ci.transformed(by: CGAffineTransform(scaleX: s, y: s))
        }
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return ciContext.jpegRepresentation(of: ci, colorSpace: cs, options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.88])
    }
}
