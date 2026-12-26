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
        baseRecipe: EditRecipe = .identity,
        naturalCamera: Bool = true,
        strength: Double = 1.0
    ) -> EditRecipe {
        let s = clamp(strength, 0, 1)
        guard s > 0.001 else { return baseRecipe }
        var out = baseRecipe
        out.wb = blendWhiteBalance(WhiteBalanceSettings(), solvedWhiteBalance(stats: stats), s)
        out.tone = blendTone(ToneSettings(), solvedBasicTone(stats: stats), s)
        return out
    }

    public static func solveWhiteBalance(stats: SceneStats, baseRecipe: EditRecipe) -> EditRecipe {
        var out = baseRecipe
        out.wb = solvedWhiteBalance(stats: stats)
        return out
    }

    public static func solveBasicTone(stats: SceneStats, baseRecipe: EditRecipe) -> EditRecipe {
        var out = baseRecipe
        out.tone = solvedBasicTone(stats: stats)
        return out
    }

    private static func solvedWhiteBalance(stats: SceneStats) -> WhiteBalanceSettings {
        WhiteBalanceSettings(temp: clamp(5500 - stats.warmthBias * 900, 3800, 7500), tint: 0)
    }

    private static func solvedBasicTone(stats: SceneStats) -> ToneSettings {
        ToneSettings(
            exposure: solvedExposure(stats: stats),
            contrast: stats.dynamicRange < 0.65 ? 0.26 : 0.20,
            highlights: solvedHighlights(stats: stats),
            shadows: solvedShadows(stats: stats),
            whites: solvedWhites(stats: stats),
            blacks: solvedBlacks(stats: stats)
        )
    }

    private static func solvedExposure(stats: SceneStats) -> Double {
        let targetMean = stats.category == .indoorLowLight ? 0.44 : 0.48
        let rawEV = clamp((targetMean - stats.meanLuminance) * 1.25, -1.2, 1.25)
        let applyHeadroomGuard = stats.category != .backlit && stats.meanLuminance >= 0.32 && stats.p95Luminance > 0.78
        let maxSafeEV = applyHeadroomGuard ? clamp((0.94 - stats.p95Luminance) * 0.9, 0.0, 0.35) : 1.25
        return min(rawEV, maxSafeEV)
    }

    private static func solvedShadows(stats: SceneStats) -> Double {
        let pressure = clamp(stats.shadowClippedRatio * 5.0 + max(stats.darkToneRatio - 0.18, 0.0) * 0.9, 0.0, 1.0)
        let lifted = clamp(0.14 + pressure * 0.28, 0.14, 0.42)
        return stats.category == .backlit ? max(lifted, 0.40) : lifted
    }

    private static func solvedHighlights(stats: SceneStats) -> Double {
        let pressure = clamp(stats.highlightClippedRatio * 6.0 + max(stats.brightToneRatio - 0.10, 0.0) * 1.2, 0.0, 1.0)
        return clamp(-0.18 - pressure * 0.34, -0.52, -0.18)
    }

    private static func solvedWhites(stats: SceneStats) -> Double {
        if stats.highlightClippedRatio > 0.02 || stats.p95Luminance > 0.90 {
            return -0.06
        }
        if stats.p95Luminance < 0.82 {
            return clamp((0.86 - stats.p95Luminance) * 1.2, 0.06, 0.22)
        }
        return 0.04
    }

    private static func solvedBlacks(stats: SceneStats) -> Double {
        if stats.shadowClippedRatio > 0.04 {
            let extra = stats.shadowClippedRatio > 0.06 ? 0.04 : 0.0
            return clamp((stats.shadowClippedRatio - 0.03) * 1.5 + extra, 0.02, 0.16)
        }
        if stats.p05Luminance > 0.06 {
            return clamp(-(stats.p05Luminance - 0.03) * 1.6, -0.22, -0.08)
        }
        return -0.06
    }

    private static func blendWhiteBalance(_ a: WhiteBalanceSettings, _ b: WhiteBalanceSettings, _ t: Double) -> WhiteBalanceSettings {
        WhiteBalanceSettings(
            temp: a.temp + (b.temp - a.temp) * t,
            tint: a.tint + (b.tint - a.tint) * t
        )
    }

    private static func blendTone(_ a: ToneSettings, _ b: ToneSettings, _ t: Double) -> ToneSettings {
        ToneSettings(
            exposure: a.exposure + (b.exposure - a.exposure) * t,
            contrast: a.contrast + (b.contrast - a.contrast) * t,
            highlights: a.highlights + (b.highlights - a.highlights) * t,
            shadows: a.shadows + (b.shadows - a.shadows) * t,
            whites: a.whites + (b.whites - a.whites) * t,
            blacks: a.blacks + (b.blacks - a.blacks) * t
        )
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
