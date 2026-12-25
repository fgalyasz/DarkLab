import Foundation

public struct PixelSize: Codable, Equatable, Sendable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = max(width, 1)
        self.height = max(height, 1)
    }
}

public enum PrintTarget: Equatable, Sendable, CaseIterable {
    case a4
    case a3
    case a2
    case photo10x15

    public var label: String {
        switch self {
        case .a4: return "A4 (210 × 297 mm)"
        case .a3: return "A3 (297 × 420 mm)"
        case .a2: return "A2 (420 × 594 mm)"
        case .photo10x15: return "10 × 15 cm"
        }
    }

    public var physicalMM: (width: Double, height: Double) {
        switch self {
        case .a4: return (210, 297)
        case .a3: return (297, 420)
        case .a2: return (420, 594)
        case .photo10x15: return (100, 150)
        }
    }

    public func pixelDimensions(atDPI dpi: Double = 300, landscape: Bool = false) -> PixelSize {
        let mm = physicalMM
        let wMM = landscape ? mm.height : mm.width
        let hMM = landscape ? mm.width : mm.height
        return PixelSize(
            width: Int((wMM / 25.4 * dpi).rounded()),
            height: Int((hMM / 25.4 * dpi).rounded())
        )
    }
}

public enum PrintReadinessStatus: String, Equatable, Sendable {
    case ready
    case recommend2x
    case recommend4x
}

public struct PrintReadinessReport: Equatable, Sendable {
    public let effectiveDPI: Int
    public let status: PrintReadinessStatus
    public let recommendedUpscale: UpscaleFactor
    public let targetPixels: PixelSize

    public init(effectiveDPI: Int, status: PrintReadinessStatus, recommendedUpscale: UpscaleFactor, targetPixels: PixelSize) {
        self.effectiveDPI = effectiveDPI
        self.status = status
        self.recommendedUpscale = recommendedUpscale
        self.targetPixels = targetPixels
    }
}

public enum PrintMath {
    public static func evaluate(croppedSize: PixelSize, target: PrintTarget) -> PrintReadinessReport {
        let landscape = croppedSize.width > croppedSize.height
        let mm = target.physicalMM
        let wIn = (landscape ? mm.height : mm.width) / 25.4
        let hIn = (landscape ? mm.width : mm.height) / 25.4
        let dpi = Int(min(Double(croppedSize.width) / wIn, Double(croppedSize.height) / hIn).rounded(.down))
        let targetPx = target.pixelDimensions(atDPI: 300, landscape: landscape)
        if dpi >= 300 {
            return PrintReadinessReport(effectiveDPI: dpi, status: .ready, recommendedUpscale: .x1, targetPixels: targetPx)
        }
        if dpi >= 150 {
            return PrintReadinessReport(effectiveDPI: dpi, status: .recommend2x, recommendedUpscale: .x2, targetPixels: targetPx)
        }
        return PrintReadinessReport(effectiveDPI: dpi, status: .recommend4x, recommendedUpscale: .x4, targetPixels: targetPx)
    }
}
