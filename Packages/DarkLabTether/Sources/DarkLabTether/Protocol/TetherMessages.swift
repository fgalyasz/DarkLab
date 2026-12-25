import CoreGraphics
import Foundation

public struct NormalizedPoint: Sendable, Codable, Equatable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = min(max(x, 0.0), 1.0)
        self.y = min(max(y, 0.0), 1.0)
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public enum CoordinateMapper {
    public static func viewToNormalized(
        point: CGPoint,
        viewSize: CGSize,
        imageSize: CGSize,
        isMirrored: Bool = false
    ) -> NormalizedPoint? {
        guard viewSize.width > 0, viewSize.height > 0, imageSize.width > 0, imageSize.height > 0 else {
            return nil
        }
        let rect = aspectFitRect(imageSize: imageSize, in: viewSize)
        guard rect.width > 0, rect.height > 0 else { return nil }
        let nx = (point.x - rect.minX) / rect.width
        let ny = (point.y - rect.minY) / rect.height
        let clampedX = min(max(nx, 0.0), 1.0)
        let clampedY = min(max(ny, 0.0), 1.0)
        return NormalizedPoint(x: isMirrored ? (1.0 - clampedX) : clampedX, y: clampedY)
    }

    public static func aspectFitRect(imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        let scale = min(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (containerSize.width - w) * 0.5,
            y: (containerSize.height - h) * 0.5,
            width: w,
            height: h
        )
    }
}

public struct TetherFocusCommand: Sendable, Codable, Equatable {
    public let focusPoint: NormalizedPoint?
    public let exposurePoint: NormalizedPoint?
    public let lockAF: Bool
    public let lockAE: Bool
    public let manualLensPosition: Double?

    public init(
        focusPoint: NormalizedPoint? = nil,
        exposurePoint: NormalizedPoint? = nil,
        lockAF: Bool = false,
        lockAE: Bool = false,
        manualLensPosition: Double? = nil
    ) {
        self.focusPoint = focusPoint
        self.exposurePoint = exposurePoint
        self.lockAF = lockAF
        self.lockAE = lockAE
        self.manualLensPosition = manualLensPosition.map { min(max($0, 0.0), 1.0) }
    }
}

public struct TetherCaptureRequest: Sendable, Codable, Equatable {
    public let requestId: String
    public let triggerMode: TriggerMode
    public let aebStepEV: Double
    public let intervalSeconds: Double
    public let intervalCount: Int
    public let saveTarget: SaveTarget
    public let albumName: String
    public let sendFullFile: Bool

    public init(
        requestId: String = UUID().uuidString,
        triggerMode: TriggerMode = .single,
        aebStepEV: Double = 1.0,
        intervalSeconds: Double = 3.0,
        intervalCount: Int = 5,
        saveTarget: SaveTarget = .iPhoneApplePhotos,
        albumName: String = "DarkLab Tether",
        sendFullFile: Bool = false
    ) {
        self.requestId = requestId
        self.triggerMode = triggerMode
        self.aebStepEV = aebStepEV
        self.intervalSeconds = intervalSeconds
        self.intervalCount = intervalCount
        self.saveTarget = saveTarget
        self.albumName = albumName
        self.sendFullFile = sendFullFile
    }
}

public struct TetherCaptureResult: Sendable, Codable, Equatable {
    public let requestId: String
    public let filename: String
    public let format: CaptureFormat
    public let megapixels: Int
    public let savedToPhonePhotos: Bool
    public let phoneAssetLocalId: String?
    public let capturedAt: Date
    public let errorMessage: String?

    public init(
        requestId: String,
        filename: String,
        format: CaptureFormat,
        megapixels: Int,
        savedToPhonePhotos: Bool,
        phoneAssetLocalId: String? = nil,
        capturedAt: Date = Date(),
        errorMessage: String? = nil
    ) {
        self.requestId = requestId
        self.filename = filename
        self.format = format
        self.megapixels = megapixels
        self.savedToPhonePhotos = savedToPhonePhotos
        self.phoneAssetLocalId = phoneAssetLocalId
        self.capturedAt = capturedAt
        self.errorMessage = errorMessage
    }
}

public struct TetherTelemetry: Sendable, Codable, Equatable {
    public let liveShutterSeconds: Double
    public let liveISO: Double
    public let physicalAperture: Double
    public let exposureOffsetEV: Double
    public let lensPosition: Double
    public let rollDegrees: Double
    public let pitchDegrees: Double
    public let batteryLevel: Double
    public let thermalState: String
    public let availableStorageMB: Int
    public let isBlackoutActive: Bool
    public let portraitDepthActive: Bool

    public init(
        liveShutterSeconds: Double = 1.0 / 125.0,
        liveISO: Double = 100,
        physicalAperture: Double = 1.78,
        exposureOffsetEV: Double = 0.0,
        lensPosition: Double = 0.5,
        rollDegrees: Double = 0.0,
        pitchDegrees: Double = 0.0,
        batteryLevel: Double = 1.0,
        thermalState: String = "Nominal",
        availableStorageMB: Int = 32768,
        isBlackoutActive: Bool = false,
        portraitDepthActive: Bool = false
    ) {
        self.liveShutterSeconds = liveShutterSeconds
        self.liveISO = liveISO
        self.physicalAperture = physicalAperture
        self.exposureOffsetEV = exposureOffsetEV
        self.lensPosition = lensPosition
        self.rollDegrees = rollDegrees
        self.pitchDegrees = pitchDegrees
        self.batteryLevel = batteryLevel
        self.thermalState = thermalState
        self.availableStorageMB = availableStorageMB
        self.isBlackoutActive = isBlackoutActive
        self.portraitDepthActive = portraitDepthActive
    }
}

public enum TetherControlMessage: Sendable, Codable, Equatable {
    case hello(deviceName: String, protocolVersion: Int)
    case pairChallenge(hostId: String)
    case pairVerify(pin6: String)
    case pairAccepted(deviceName: String)
    case pairRejected(reason: String)
    case capabilities(CameraCapabilities)
    case updateSettings(CameraSettings)
    case focusCommand(TetherFocusCommand)
    case captureRequest(TetherCaptureRequest)
    case captureProgress(requestId: String, step: Int, total: Int)
    case captureResult(TetherCaptureResult)
    case setBlackout(Bool)
    case telemetry(TetherTelemetry)
    case ping
    case pong
}
