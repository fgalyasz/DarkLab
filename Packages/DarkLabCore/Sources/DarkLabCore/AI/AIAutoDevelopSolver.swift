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
        p95Luminance: Double = 0.92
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
        let targetMean = stats.category == .indoorLowLight ? 0.44 : 0.50
        r.tone.exposure = clamp((targetMean - stats.meanLuminance) * 1.6, -1.2, 1.4)
        let shadowPressure = clamp(stats.shadowClippedRatio * 6.0 + max(stats.darkToneRatio - 0.14, 0.0) * 1.4, 0.0, 1.0)
        r.tone.shadows = clamp(0.18 + shadowPressure * 0.44, 0.18, 0.62)
        r.tone.highlights = stats.highlightClippedRatio > 0.02
            ? clamp(-0.20 - stats.highlightClippedRatio * 3.0, -0.55, -0.20)
            : -0.14
        r.tone.whites = stats.highlightClippedRatio > 0.04 ? -0.14 : 0.06
        let hasHeavyShadows = stats.shadowClippedRatio > 0.005 || stats.darkToneRatio > 0.18 || stats.p05Luminance < 0.08
        if hasHeavyShadows {
            r.tone.blacks = clamp(0.06 + shadowPressure * 0.20, 0.06, 0.26)
        } else if stats.p05Luminance > 0.14 && stats.shadowClippedRatio < 0.002 {
            r.tone.blacks = -0.06
        } else {
            r.tone.blacks = 0.0
        }
        if stats.shadowClippedRatio > 0.02 || stats.p05Luminance < 0.04 {
            r.toneCurve.darks = clamp(0.06 + stats.shadowClippedRatio * 1.2, 0.06, 0.18)
        }
        r.tone.contrast = shadowPressure > 0.35 ? 0.04 : (stats.dynamicRange < 0.55 ? 0.14 : 0.08)
    }

    private static func applySceneColor(stats: SceneStats, into r: inout EditRecipe) {
        r.wb.temp = clamp(5500 - stats.warmthBias * 900, 3800, 7500)
        switch stats.category {
        case .portrait, .group:
            r.presence.vibrance = 0.12
            r.hsl.orange.luminance = 0.08
        case .landscape, .goldenHour:
            r.presence.vibrance = 0.22
            r.presence.dehaze = 0.12
        case .backlit:
            r.tone.shadows = max(r.tone.shadows, 0.45)
            r.masks = [LocalMask(kind: .subject, name: "AI Subject Relight", exposure: 0.35, contrast: 0.06)]
        case .indoorLowLight:
            r.detail.luminanceNR = 0.32
            r.detail.colorNR = 0.25
        case .food, .architecture, .general:
            r.presence.vibrance = 0.15
        }
    }

    private static func applyDeSmartphoneCalibration(stats: SceneStats, into r: inout EditRecipe) {
        r.presence.texture = stats.hasFaces ? -0.14 : -0.08
        r.presence.clarity = stats.hasFaces ? -0.05 : 0.08
        r.detail.deSmartphoneHalo = 0.45
        r.toneCurve.highlightsLift = -0.08
        r.filmGrain = FilmGrainPreset.naturalSensor.settings
        r.printIntent.deSmartphone = true
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
