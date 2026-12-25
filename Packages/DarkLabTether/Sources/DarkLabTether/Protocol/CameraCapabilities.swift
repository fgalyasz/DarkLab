import Foundation

public enum LensKind: String, Sendable, Codable, CaseIterable {
    case ultraWide
    case wide
    case telephoto
    case front
}

public struct LensOption: Sendable, Codable, Equatable, Identifiable {
    public let id: String
    public let kind: LensKind
    public let label: String
    public let focalLengthMM: Int
    public let zoomFactor: Double
    public let physicalAperture: Double
    public let supportsDepth: Bool
    public let maxMegapixels: Int

    public init(
        id: String,
        kind: LensKind,
        label: String,
        focalLengthMM: Int,
        zoomFactor: Double,
        physicalAperture: Double,
        supportsDepth: Bool,
        maxMegapixels: Int
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.focalLengthMM = focalLengthMM
        self.zoomFactor = zoomFactor
        self.physicalAperture = physicalAperture
        self.supportsDepth = supportsDepth
        self.maxMegapixels = maxMegapixels
    }
}

public enum CaptureFormat: String, Sendable, Codable, CaseIterable {
    case proRAW
    case heif
    case jpeg
    case bayerRAW
    case proRAWPlusHEIF

    public var displayName: String {
        switch self {
        case .proRAW: return "ProRAW"
        case .heif: return "HEIF"
        case .jpeg: return "JPEG"
        case .bayerRAW: return "RAW"
        case .proRAWPlusHEIF: return "ProRAW+HEIF"
        }
    }

    public var isRawFormat: Bool {
        self == .proRAW || self == .bayerRAW || self == .proRAWPlusHEIF
    }
}

public enum ResolutionPreset: Int, Sendable, Codable, CaseIterable {
    case mp12 = 12
    case mp24 = 24
    case mp48 = 48

    public var label: String { "\(rawValue) MP" }
}

public struct CameraCapabilities: Sendable, Codable, Equatable {
    public let deviceName: String
    public let modelIdentifier: String
    public let lenses: [LensOption]
    public let supportedFormats: [CaptureFormat]
    public let supportedResolutions: [ResolutionPreset]
    public let supportsProRAW: Bool
    public let supportsPortraitDepth: Bool
    public let minISO: Double
    public let maxISO: Double
    public let minShutterSeconds: Double
    public let maxShutterSeconds: Double
    public let hasFlash: Bool
    public let hasTorch: Bool

    public init(
        deviceName: String,
        modelIdentifier: String,
        lenses: [LensOption],
        supportedFormats: [CaptureFormat],
        supportedResolutions: [ResolutionPreset],
        supportsProRAW: Bool,
        supportsPortraitDepth: Bool,
        minISO: Double,
        maxISO: Double,
        minShutterSeconds: Double,
        maxShutterSeconds: Double,
        hasFlash: Bool,
        hasTorch: Bool
    ) {
        self.deviceName = deviceName
        self.modelIdentifier = modelIdentifier
        self.lenses = lenses
        self.supportedFormats = supportedFormats
        self.supportedResolutions = supportedResolutions
        self.supportsProRAW = supportsProRAW
        self.supportsPortraitDepth = supportsPortraitDepth
        self.minISO = minISO
        self.maxISO = maxISO
        self.minShutterSeconds = minShutterSeconds
        self.maxShutterSeconds = maxShutterSeconds
        self.hasFlash = hasFlash
        self.hasTorch = hasTorch
    }

    public static let iPhone16ProMock = CameraCapabilities(
        deviceName: "iPhone 16 Pro (Simulator)",
        modelIdentifier: "iPhone17,1",
        lenses: [
            LensOption(id: "ultraWide", kind: .ultraWide, label: "0.5×", focalLengthMM: 13, zoomFactor: 0.5, physicalAperture: 2.2, supportsDepth: false, maxMegapixels: 48),
            LensOption(id: "wide", kind: .wide, label: "1×", focalLengthMM: 24, zoomFactor: 1.0, physicalAperture: 1.78, supportsDepth: true, maxMegapixels: 48),
            LensOption(id: "tele5x", kind: .telephoto, label: "5×", focalLengthMM: 120, zoomFactor: 5.0, physicalAperture: 2.8, supportsDepth: true, maxMegapixels: 12),
            LensOption(id: "front", kind: .front, label: "Front", focalLengthMM: 23, zoomFactor: 1.0, physicalAperture: 1.9, supportsDepth: true, maxMegapixels: 12)
        ],
        supportedFormats: [.proRAW, .heif, .jpeg, .bayerRAW, .proRAWPlusHEIF],
        supportedResolutions: [.mp12, .mp24, .mp48],
        supportsProRAW: true,
        supportsPortraitDepth: true,
        minISO: 50,
        maxISO: 3200,
        minShutterSeconds: 1.0 / 8000.0,
        maxShutterSeconds: 1.0,
        hasFlash: true,
        hasTorch: true
    )
}
