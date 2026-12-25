import Foundation

public enum ExposureMode: String, Sendable, Codable, CaseIterable {
    case program
    case shutterPriority
    case isoPriority
    case manual

    public var shortCode: String {
        switch self {
        case .program: return "P"
        case .shutterPriority: return "S"
        case .isoPriority: return "ISO"
        case .manual: return "M"
        }
    }
}

public enum WhiteBalanceMode: String, Sendable, Codable, CaseIterable {
    case auto
    case daylight
    case cloudy
    case shade
    case tungsten
    case fluorescent
    case custom
}

public enum FocusMode: String, Sendable, Codable, CaseIterable {
    case continuousAF
    case singleAF
    case locked
    case manual
}

public enum FlashMode: String, Sendable, Codable, CaseIterable {
    case auto
    case on
    case off
}

public enum AspectRatioOption: String, Sendable, Codable, CaseIterable {
    case ratio4x3 = "4:3"
    case ratio3x2 = "3:2"
    case ratio16x9 = "16:9"
    case ratio1x1 = "1:1"
}

public enum QualityPriority: String, Sendable, Codable, CaseIterable {
    case speed
    case balanced
    case quality
}

public enum TriggerMode: String, Sendable, Codable, CaseIterable {
    case single
    case timer3s
    case timer10s
    case aeb3Bracket
    case intervalometer
}

public enum SaveTarget: String, Sendable, Codable, CaseIterable {
    case iPhoneApplePhotos
    case macApplePhotosDirect
}

public struct PortraitSettings: Sendable, Codable, Equatable {
    public var isEnabled: Bool
    public var simulatedAperture: Double

    public init(isEnabled: Bool = false, simulatedAperture: Double = 2.0) {
        self.isEnabled = isEnabled
        self.simulatedAperture = ApertureStopTable.nearest(to: simulatedAperture)
    }
}

public struct CameraSettings: Sendable, Codable, Equatable {
    public var lensId: String
    public var format: CaptureFormat
    public var resolution: ResolutionPreset
    public var aspectRatio: AspectRatioOption
    public var qualityPriority: QualityPriority
    public var exposureMode: ExposureMode
    public var evBiasThirds: Int
    public var shutterSeconds: Double
    public var iso: Double
    public var autoISOCap: Double
    public var focusMode: FocusMode
    public var manualFocusPosition: Double
    public var whiteBalanceMode: WhiteBalanceMode
    public var kelvin: Int
    public var tint: Int
    public var flashMode: FlashMode
    public var torchLevel: Double
    public var portrait: PortraitSettings
    public var saveTarget: SaveTarget
    public var albumName: String

    public init(
        lensId: String = "wide",
        format: CaptureFormat = .proRAW,
        resolution: ResolutionPreset = .mp48,
        aspectRatio: AspectRatioOption = .ratio4x3,
        qualityPriority: QualityPriority = .quality,
        exposureMode: ExposureMode = .program,
        evBiasThirds: Int = 0,
        shutterSeconds: Double = 1.0 / 125.0,
        iso: Double = 100,
        autoISOCap: Double = 1600,
        focusMode: FocusMode = .continuousAF,
        manualFocusPosition: Double = 0.5,
        whiteBalanceMode: WhiteBalanceMode = .auto,
        kelvin: Int = 5500,
        tint: Int = 0,
        flashMode: FlashMode = .auto,
        torchLevel: Double = 0,
        portrait: PortraitSettings = PortraitSettings(),
        saveTarget: SaveTarget = .iPhoneApplePhotos,
        albumName: String = "DarkLab Tether"
    ) {
        self.lensId = lensId
        self.format = format
        self.resolution = resolution
        self.aspectRatio = aspectRatio
        self.qualityPriority = qualityPriority
        self.exposureMode = exposureMode
        self.evBiasThirds = evBiasThirds
        self.shutterSeconds = shutterSeconds
        self.iso = iso
        self.autoISOCap = autoISOCap
        self.focusMode = focusMode
        self.manualFocusPosition = manualFocusPosition
        self.whiteBalanceMode = whiteBalanceMode
        self.kelvin = kelvin
        self.tint = tint
        self.flashMode = flashMode
        self.torchLevel = torchLevel
        self.portrait = portrait
        self.saveTarget = saveTarget
        self.albumName = albumName
    }
}

public enum CameraSettingsValidator {
    public static func validated(_ settings: CameraSettings, against caps: CameraCapabilities) -> CameraSettings {
        var out = settings
        out.portrait.isEnabled = out.portrait.isEnabled && caps.supportsPortraitDepth
        out.portrait.simulatedAperture = ApertureStopTable.nearest(to: out.portrait.simulatedAperture)
        out = validateLens(out, against: caps)
        out = validateFormat(out, against: caps)
        out = validateResolution(out, against: caps)
        out = validateExposureAndFocus(out, against: caps)
        return out
    }

    private static func validateLens(_ settings: CameraSettings, against caps: CameraCapabilities) -> CameraSettings {
        var out = settings
        let pool = out.portrait.isEnabled ? caps.lenses.filter(\.supportsDepth) : caps.lenses
        if let match = pool.first(where: { $0.id == out.lensId }) {
            out.lensId = match.id
        } else if let first = pool.first ?? caps.lenses.first {
            out.lensId = first.id
        }
        return out
    }

    private static func validateFormat(_ settings: CameraSettings, against caps: CameraCapabilities) -> CameraSettings {
        var out = settings
        if out.portrait.isEnabled && out.format.isRawFormat {
            out.format = caps.supportedFormats.contains(.heif) ? .heif : .jpeg
        }
        if !caps.supportedFormats.contains(out.format) {
            out.format = caps.supportedFormats.first ?? .jpeg
        }
        if !caps.supportsProRAW && out.format.isRawFormat {
            out.format = caps.supportedFormats.first(where: { !$0.isRawFormat }) ?? .jpeg
        }
        return out
    }

    private static func validateResolution(_ settings: CameraSettings, against caps: CameraCapabilities) -> CameraSettings {
        var out = settings
        let lensMax = caps.lenses.first(where: { $0.id == out.lensId })?.maxMegapixels ?? 12
        let allowed = caps.supportedResolutions.filter { $0.rawValue <= lensMax }
        if !allowed.contains(out.resolution) {
            out.resolution = allowed.last ?? .mp12
        }
        return out
    }

    private static func validateExposureAndFocus(_ settings: CameraSettings, against caps: CameraCapabilities) -> CameraSettings {
        var out = settings
        out.evBiasThirds = EVStepTable.clampThirds(out.evBiasThirds)
        out.shutterSeconds = ShutterStopTable.nearestStop(
            to: out.shutterSeconds,
            min: caps.minShutterSeconds,
            max: caps.maxShutterSeconds
        ).seconds
        out.iso = ISOStopTable.nearest(to: out.iso, min: caps.minISO, max: caps.maxISO)
        out.autoISOCap = ISOStopTable.nearest(to: out.autoISOCap, min: caps.minISO, max: caps.maxISO)
        out.manualFocusPosition = min(max(out.manualFocusPosition, 0.0), 1.0)
        out.kelvin = min(max(out.kelvin, 2500), 10000)
        out.tint = min(max(out.tint, -150), 150)
        out.torchLevel = caps.hasTorch ? min(max(out.torchLevel, 0.0), 1.0) : 0.0
        if !caps.hasFlash { out.flashMode = .off }
        return out
    }
}
