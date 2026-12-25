import Foundation

public enum SceneCategory: String, Codable, Equatable, Sendable, CaseIterable {
    case portrait
    case group
    case landscape
    case goldenHour
    case indoorLowLight
    case food
    case architecture
    case backlit
    case general
}

public struct SceneStats: Codable, Equatable, Sendable {
    public var category: SceneCategory
    public var meanLuminance: Double
    public var highlightClippedRatio: Double
    public var shadowClippedRatio: Double
    public var dynamicRange: Double
    public var saturationMean: Double
    public var warmthBias: Double
    public var hasFaces: Bool
    public var darkToneRatio: Double
    public var brightToneRatio: Double
    public var p05Luminance: Double
    public var p95Luminance: Double

    public init(
        category: SceneCategory = .general,
        meanLuminance: Double = 0.45,
        highlightClippedRatio: Double = 0.01,
        shadowClippedRatio: Double = 0.01,
        dynamicRange: Double = 0.70,
        saturationMean: Double = 0.35,
        warmthBias: Double = 0.0,
        hasFaces: Bool = false,
        darkToneRatio: Double = 0.15,
        p05Luminance: Double = 0.05,
        p95Luminance: Double = 0.92,
        brightToneRatio: Double = 0.15
    ) {
        self.category = category
        self.meanLuminance = meanLuminance
        self.highlightClippedRatio = highlightClippedRatio
        self.shadowClippedRatio = shadowClippedRatio
        self.dynamicRange = dynamicRange
        self.saturationMean = saturationMean
        self.warmthBias = warmthBias
        self.hasFaces = hasFaces
        self.darkToneRatio = darkToneRatio
        self.p05Luminance = p05Luminance
        self.p95Luminance = p95Luminance
        self.brightToneRatio = brightToneRatio
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        category = try c.decodeIfPresent(SceneCategory.self, forKey: .category) ?? .general
        meanLuminance = try c.decodeIfPresent(Double.self, forKey: .meanLuminance) ?? 0.45
        highlightClippedRatio = try c.decodeIfPresent(Double.self, forKey: .highlightClippedRatio) ?? 0.01
        shadowClippedRatio = try c.decodeIfPresent(Double.self, forKey: .shadowClippedRatio) ?? 0.01
        dynamicRange = try c.decodeIfPresent(Double.self, forKey: .dynamicRange) ?? 0.70
        saturationMean = try c.decodeIfPresent(Double.self, forKey: .saturationMean) ?? 0.35
        warmthBias = try c.decodeIfPresent(Double.self, forKey: .warmthBias) ?? 0.0
        hasFaces = try c.decodeIfPresent(Bool.self, forKey: .hasFaces) ?? false
        darkToneRatio = try c.decodeIfPresent(Double.self, forKey: .darkToneRatio) ?? 0.15
        p05Luminance = try c.decodeIfPresent(Double.self, forKey: .p05Luminance) ?? 0.05
        p95Luminance = try c.decodeIfPresent(Double.self, forKey: .p95Luminance) ?? 0.92
        brightToneRatio = try c.decodeIfPresent(Double.self, forKey: .brightToneRatio) ?? 0.15
    }
}

public enum AIAutoDevelopSolver {
    public static func solve(
        stats: SceneStats,
        naturalCamera: Bool = true,
        strength: Double = 1.0
    ) -> EditRecipe {
        let s = min(max(strength, 0), 1)
        var target = EditRecipe.identity
        applyExposureAndContrast(stats: stats, into: &target)
        applySceneColor(stats: stats, into: &target)
        if naturalCamera {
            applyDeSmartphoneCalibration(stats: stats, into: &target)
        }
        return RecipeSync.blend(from: .identity, to: target, amount: s)
    }

    private static func applyExposureAndContrast(stats: SceneStats, into r: inout EditRecipe) {
        let targetMean = stats.category == .indoorLowLight ? 0.44 : 0.48
        let rawEV = clamp((targetMean - stats.meanLuminance) * 1.25, -1.2, 1.25)
        let applyHeadroomGuard = stats.category != .backlit && stats.meanLuminance >= 0.32 && stats.p95Luminance > 0.78
        let maxSafeEV = applyHeadroomGuard ? clamp((0.94 - stats.p95Luminance) * 0.9, 0.0, 0.35) : 1.25
        r.tone.exposure = min(rawEV, maxSafeEV)
        let shadowPressure = clamp(stats.shadowClippedRatio * 5.0 + max(stats.darkToneRatio - 0.18, 0.0) * 0.9, 0.0, 1.0)
        r.tone.shadows = clamp(0.14 + shadowPressure * 0.28, 0.14, 0.42)
        let highlightPressure = clamp(stats.highlightClippedRatio * 6.0 + max(stats.brightToneRatio - 0.10, 0.0) * 1.2, 0.0, 1.0)
        r.tone.highlights = clamp(-0.18 - highlightPressure * 0.34, -0.52, -0.18)
        if stats.highlightClippedRatio > 0.02 || stats.p95Luminance > 0.90 {
            r.tone.whites = -0.06
        } else if stats.p95Luminance < 0.82 {
            r.tone.whites = clamp((0.86 - stats.p95Luminance) * 1.2, 0.06, 0.22)
        } else {
            r.tone.whites = 0.04
        }
        if stats.shadowClippedRatio > 0.04 {
            r.tone.blacks = clamp((stats.shadowClippedRatio - 0.03) * 1.5, 0.02, 0.12)
        } else if stats.p05Luminance > 0.06 {
            r.tone.blacks = clamp(-(stats.p05Luminance - 0.03) * 1.6, -0.22, -0.08)
        } else {
            r.tone.blacks = -0.06
        }
        if stats.shadowClippedRatio > 0.06 {
            r.toneCurve.darks = 0.06
        }
        r.tone.contrast = stats.dynamicRange < 0.65 ? 0.26 : 0.20
    }

    private static func applySceneColor(stats: SceneStats, into r: inout EditRecipe) {
        r.wb.temp = clamp(5500 - stats.warmthBias * 900, 3800, 7500)
        switch stats.category {
        case .portrait, .group:
            r.presence.vibrance = 0.16
            r.hsl.orange.luminance = stats.meanLuminance < 0.34 ? 0.04 : 0.0
        case .landscape, .goldenHour:
            r.presence.vibrance = 0.24
            r.presence.dehaze = 0.12
        case .backlit:
            r.tone.shadows = max(r.tone.shadows, 0.40)
            r.masks = [LocalMask(kind: .subject, name: "AI Subject Relight", exposure: 0.35, contrast: 0.06)]
        case .indoorLowLight:
            r.detail.luminanceNR = 0.28
            r.detail.colorNR = 0.22
            r.presence.vibrance = 0.14
        case .food, .architecture, .general:
            r.presence.vibrance = 0.18
        }
        if stats.p05Luminance > 0.08 {
            r.presence.dehaze = max(r.presence.dehaze, 0.08)
        }
    }

    private static func applyDeSmartphoneCalibration(stats: SceneStats, into r: inout EditRecipe) {
        r.presence.texture = stats.hasFaces ? -0.02 : 0.08
        r.presence.clarity = stats.hasFaces ? 0.12 : 0.16
        r.detail.deSmartphoneHalo = 0.30
        r.filmGrain = FilmGrainPreset.naturalSensor.settings
        r.printIntent.deSmartphone = true
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
