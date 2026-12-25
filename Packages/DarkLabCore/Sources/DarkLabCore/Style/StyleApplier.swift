import Foundation

public enum StyleApplier {
    public static func apply(
        style: StyleSignature,
        to base: EditRecipe = .identity,
        normalizedStats: OKLabStats? = nil,
        intensity: Double = 1.0,
        protectSkinTones: Bool = true
    ) -> EditRecipe {
        var normalized = base
        if let stats = normalizedStats {
            normalized = normalizeBase(base, stats: stats)
        }
        var stylized = applyStyleGrade(style, onto: normalized, protectSkin: protectSkinTones)
        let t = min(max(intensity, 0), 1)
        stylized = RecipeSync.blend(from: normalized, to: stylized, amount: t)
        stylized.colorGrading = blendGrading(normalized.colorGrading, stylized.colorGrading, t)
        stylized.toneCurve = t > 0.05 ? stylized.toneCurve : normalized.toneCurve
        return stylized
    }

    private static func normalizeBase(_ base: EditRecipe, stats: OKLabStats) -> EditRecipe {
        let neutral = OKLabStats(meanL: 0.50, meanA: 0.0, meanB: 0.0, sampleCount: 100)
        return ToneMatchSolver.solve(reference: neutral, target: stats, baseRecipe: base, anchor: .globalTone, strength: 0.65).recipe
    }

    private static func applyStyleGrade(_ style: StyleSignature, onto base: EditRecipe, protectSkin: Bool) -> EditRecipe {
        var out = base
        out.tone.contrast = min(max(base.tone.contrast + style.contrast, -1), 1)
        out.toneCurve.shadowsLift = style.matteBlackLift
        out.toneCurve.highlightsLift = style.highlightsFade
        out.presence.vibrance = style.vibrance
        out.presence.saturation = style.saturation
        out.wb.temp = min(max(base.wb.temp + style.warmth, 3000), 8500)
        let wheelScale = protectSkin ? 0.55 : 1.0
        out.colorGrading.shadows = scaleWheel(style.shadowsWheel, wheelScale)
        out.colorGrading.highlights = scaleWheel(style.highlightsWheel, wheelScale)
        if protectSkin { out.hsl.orange.saturation = 0.05 }
        out.filmGrain = style.filmGrain
        return out
    }

    private static func scaleWheel(_ w: ColorWheel, _ factor: Double) -> ColorWheel {
        ColorWheel(hue: w.hue, saturation: w.saturation * factor, luminance: w.luminance * factor)
    }

    private static func blendGrading(_ a: ColorGradingSettings, _ b: ColorGradingSettings, _ t: Double) -> ColorGradingSettings {
        ColorGradingSettings(
            shadows: ColorWheel(hue: b.shadows.hue, saturation: a.shadows.saturation + (b.shadows.saturation - a.shadows.saturation) * t, luminance: b.shadows.luminance * t),
            midtones: b.midtones,
            highlights: ColorWheel(hue: b.highlights.hue, saturation: a.highlights.saturation + (b.highlights.saturation - a.highlights.saturation) * t, luminance: b.highlights.luminance * t),
            global: b.global,
            balance: b.balance,
            blending: b.blending
        )
    }
}
