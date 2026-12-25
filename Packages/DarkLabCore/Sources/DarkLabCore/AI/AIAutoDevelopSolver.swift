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

    public init(
        category: SceneCategory = .general,
        meanLuminance: Double = 0.45,
        highlightClippedRatio: Double = 0.01,
        shadowClippedRatio: Double = 0.01,
        dynamicRange: Double = 0.70,
        saturationMean: Double = 0.35,
        warmthBias: Double = 0.0,
        hasFaces: Bool = false
    ) {
        self.category = category
        self.meanLuminance = meanLuminance
        self.highlightClippedRatio = highlightClippedRatio
        self.shadowClippedRatio = shadowClippedRatio
        self.dynamicRange = dynamicRange
        self.saturationMean = saturationMean
        self.warmthBias = warmthBias
        self.hasFaces = hasFaces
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
        let targetMean = stats.category == .indoorLowLight ? 0.40 : 0.48
        let evDelta = clamp((targetMean - stats.meanLuminance) * 2.2, -1.6, 1.6)
        r.tone.exposure = evDelta
        r.tone.highlights = stats.highlightClippedRatio > 0.03 ? -0.45 : -0.15
        r.tone.shadows = stats.shadowClippedRatio > 0.04 ? 0.38 : 0.14
        r.tone.contrast = stats.dynamicRange < 0.55 ? 0.16 : 0.06
        r.tone.whites = stats.highlightClippedRatio > 0.05 ? -0.15 : 0.08
        r.tone.blacks = stats.shadowClippedRatio > 0.05 ? 0.10 : -0.06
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
