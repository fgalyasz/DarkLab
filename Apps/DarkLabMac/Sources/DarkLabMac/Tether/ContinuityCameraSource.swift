@preconcurrency import AVFoundation
import CoreImage
import DarkLabRender
import Foundation

public struct ContinuityDeviceInfo: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public final class ContinuityCameraSource: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tenprintsoftware.darklab.continuity")
    private var session: AVCaptureSession?
    public var onFrame: (@Sendable (CGImage) -> Void)?

    public static func availableDevices() -> [ContinuityDeviceInfo] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.continuityCamera, .external, .builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices.map { ContinuityDeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
    }

    public func start(deviceId: String) {
        stop()
        guard let device = AVCaptureDevice(uniqueID: deviceId),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        let newSession = AVCaptureSession()
        newSession.sessionPreset = .hd1920x1080
        guard newSession.canAddInput(input) else { return }
        newSession.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard newSession.canAddOutput(output) else { return }
        newSession.addOutput(output)
        session = newSession
        queue.async { newSession.startRunning() }
    }

    public func stop() {
        let current = session
        session = nil
        if let current {
            queue.async { current.stopRunning() }
        }
    }

    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        if let cg = MetalKernelLibrary.shared.ciContext.createCGImage(ci, from: ci.extent) {
            onFrame?(cg)
        }
    }
}
