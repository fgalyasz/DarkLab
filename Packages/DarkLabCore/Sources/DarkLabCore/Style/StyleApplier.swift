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
        out.tone.contrast = clamp(base.tone.contrast + style.contrast, -1, 1)
        out.toneCurve.shadowsLift = clamp(base.toneCurve.shadowsLift + style.matteBlackLift, 0, 0.35)
        out.toneCurve.highlightsLift = clamp(base.toneCurve.highlightsLift + style.highlightsFade, -0.35, 0.35)
        out.presence.vibrance = clamp(base.presence.vibrance + style.vibrance, -1, 1)
        out.presence.saturation = clamp(base.presence.saturation + style.saturation, -1, 1)
        out.wb.temp = clamp(base.wb.temp + style.warmth, 3000, 8500)
        let wheelScale = protectSkin ? 0.55 : 1.0
        out.colorGrading.shadows = composeWheel(base.colorGrading.shadows, scaleWheel(style.shadowsWheel, wheelScale))
        out.colorGrading.highlights = composeWheel(base.colorGrading.highlights, scaleWheel(style.highlightsWheel, wheelScale))
        if protectSkin {
            out.hsl.orange.saturation = clamp(base.hsl.orange.saturation + 0.05, -1, 1)
        }
        if style.filmGrain.amount > 0.001 {
            if base.filmGrain.amount <= 0.001 {
                out.filmGrain = style.filmGrain
            } else {
                out.filmGrain.amount = clamp(max(base.filmGrain.amount, style.filmGrain.amount), 0, 1)
            }
        }
        return out
    }

    private static func composeWheel(_ base: ColorWheel, _ delta: ColorWheel) -> ColorWheel {
        let aRad = base.hue * .pi / 180.0
        let bRad = delta.hue * .pi / 180.0
        let x = base.saturation * cos(aRad) + delta.saturation * cos(bRad)
        let y = base.saturation * sin(aRad) + delta.saturation * sin(bRad)
        let sat = min(hypot(x, y), 1.0)
        let deg = atan2(y, x) * 180.0 / .pi
        let hue = sat < 0.001 ? 0.0 : (deg < 0 ? deg + 360.0 : deg)
        return ColorWheel(hue: hue, saturation: sat, luminance: clamp(base.luminance + delta.luminance, -1, 1))
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }

    private static func scaleWheel(_ w: ColorWheel, _ factor: Double) -> ColorWheel {
        ColorWheel(hue: w.hue, saturation: w.saturation * factor, luminance: w.luminance * factor)
    }

    private static func blendGrading(_ a: ColorGradingSettings, _ b: ColorGradingSettings, _ t: Double) -> ColorGradingSettings {
        ColorGradingSettings(
            shadows: ColorWheel(hue: b.shadows.hue, saturation: a.shadows.saturation + (b.shadows.saturation - a.shadows.saturation) * t, luminance: a.shadows.luminance + (b.shadows.luminance - a.shadows.luminance) * t),
            midtones: a.midtones,
            highlights: ColorWheel(hue: b.highlights.hue, saturation: a.highlights.saturation + (b.highlights.saturation - a.highlights.saturation) * t, luminance: a.highlights.luminance + (b.highlights.luminance - a.highlights.luminance) * t),
            global: a.global,
            balance: a.balance,
            blending: a.blending
        )
    }
}
