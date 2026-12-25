import Foundation

public enum RecipeGroup: String, CaseIterable, Sendable {
    case whiteBalance
    case tone
    case presence
    case toneCurve
    case hsl
    case colorGrading
    case detail
    case geometry
    case masks
    case vignette
    case filmGrain
    case printIntent
}

public enum RecipeSync {
    public static func apply(
        groups: Set<RecipeGroup>,
        from source: EditRecipe,
        to target: EditRecipe
    ) -> EditRecipe {
        var out = target
        for group in groups {
            copyGroup(group, from: source, into: &out)
        }
        return out
    }

    public static func blend(from base: EditRecipe, to target: EditRecipe, amount: Double) -> EditRecipe {
        let t = min(max(amount, 0), 1)
        guard t > 0.001 else { return base }
        var out = base
        out.wb.temp = lerp(base.wb.temp, target.wb.temp, t)
        out.wb.tint = lerp(base.wb.tint, target.wb.tint, t)
        out.tone = blendTone(base.tone, target.tone, t)
        out.presence = blendPresence(base.presence, target.presence, t)
        out.vignette.amount = lerp(base.vignette.amount, target.vignette.amount, t)
        out.detail = target.detail
        out.toneCurve = target.toneCurve
        out.hsl = target.hsl
        out.colorGrading = target.colorGrading
        out.masks = target.masks
        out.printIntent = target.printIntent
        out.filmGrain = target.filmGrain
        out.filmGrain.amount = lerp(base.filmGrain.amount, target.filmGrain.amount, t)
        return out
    }

    private static func copyGroup(_ group: RecipeGroup, from src: EditRecipe, into dst: inout EditRecipe) {
        switch group {
        case .whiteBalance: dst.wb = src.wb
        case .tone: dst.tone = src.tone
        case .presence: dst.presence = src.presence
        case .toneCurve: dst.toneCurve = src.toneCurve
        case .hsl: dst.hsl = src.hsl
        case .colorGrading: dst.colorGrading = src.colorGrading
        case .detail: dst.detail = src.detail
        case .geometry: dst.geometry = src.geometry
        case .masks: dst.masks = src.masks
        case .vignette: dst.vignette = src.vignette
        case .filmGrain: dst.filmGrain = src.filmGrain
        case .printIntent: dst.printIntent = src.printIntent
        }
    }

    private static func blendTone(_ a: ToneSettings, _ b: ToneSettings, _ t: Double) -> ToneSettings {
        ToneSettings(
            exposure: lerp(a.exposure, b.exposure, t),
            contrast: lerp(a.contrast, b.contrast, t),
            highlights: lerp(a.highlights, b.highlights, t),
            shadows: lerp(a.shadows, b.shadows, t),
            whites: lerp(a.whites, b.whites, t),
            blacks: lerp(a.blacks, b.blacks, t)
        )
    }

    private static func blendPresence(_ a: PresenceSettings, _ b: PresenceSettings, _ t: Double) -> PresenceSettings {
        PresenceSettings(
            texture: lerp(a.texture, b.texture, t),
            clarity: lerp(a.clarity, b.clarity, t),
            dehaze: lerp(a.dehaze, b.dehaze, t),
            vibrance: lerp(a.vibrance, b.vibrance, t),
            saturation: lerp(a.saturation, b.saturation, t)
        )
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }
}
