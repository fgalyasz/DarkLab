import Foundation

public enum RecipeGroup: String, CaseIterable, Sendable {
    case whiteBalance
    case tone
    case presence
    case toneCurve
    case hsl
    case colorGrading
    case detail
    case straighten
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

    public static func applyPreset(_ preset: EditRecipe, onto base: EditRecipe) -> EditRecipe {
        let id = EditRecipe.identity
        var out = base
        if preset.wb != id.wb { out.wb = preset.wb }
        if preset.tone != id.tone { out.tone = applyPresetTone(preset.tone, onto: base.tone, identity: id.tone) }
        if preset.presence != id.presence { out.presence = preset.presence }
        if preset.toneCurve != id.toneCurve { out.toneCurve = preset.toneCurve }
        if preset.hsl != id.hsl { out.hsl = preset.hsl }
        if preset.colorGrading != id.colorGrading { out.colorGrading = preset.colorGrading }
        if preset.detail != id.detail { out.detail = preset.detail }
        if preset.vignette != id.vignette { out.vignette = preset.vignette }
        if preset.filmGrain != id.filmGrain { out.filmGrain = preset.filmGrain }
        return out
    }

    private static func applyPresetTone(_ p: ToneSettings, onto b: ToneSettings, identity id: ToneSettings) -> ToneSettings {
        ToneSettings(
            exposure: p.exposure != id.exposure ? p.exposure : b.exposure,
            contrast: p.contrast != id.contrast ? p.contrast : b.contrast,
            highlights: p.highlights != id.highlights ? p.highlights : b.highlights,
            shadows: p.shadows != id.shadows ? p.shadows : b.shadows,
            whites: p.whites != id.whites ? p.whites : b.whites,
            blacks: p.blacks != id.blacks ? p.blacks : b.blacks
        )
    }

    public static func blend(from base: EditRecipe, to target: EditRecipe, amount: Double) -> EditRecipe {
        let t = min(max(amount, 0), 1)
        guard t > 0.001 else { return base }
        var out = base
        out.wb.temp = lerp(base.wb.temp, target.wb.temp, t)
        out.wb.tint = lerp(base.wb.tint, target.wb.tint, t)
        out.tone = blendTone(base.tone, target.tone, t)
        out.presence = blendPresence(base.presence, target.presence, t)
        out.toneCurve = blendToneCurve(base.toneCurve, target.toneCurve, t)
        out.hsl = blendHSL(base.hsl, target.hsl, t)
        out.colorGrading = blendGrading(base.colorGrading, target.colorGrading, t)
        out.detail = blendDetail(base.detail, target.detail, t)
        out.vignette.amount = lerp(base.vignette.amount, target.vignette.amount, t)
        out.vignette.feather = lerp(base.vignette.feather, target.vignette.feather, t)
        out.masks = t >= 0.5 ? target.masks : base.masks
        out.printIntent = target.printIntent
        out.filmGrain = base.filmGrain.amount > 0.001 && target.filmGrain.amount <= 0.001 ? base.filmGrain : target.filmGrain
        out.filmGrain.amount = lerp(base.filmGrain.amount, target.filmGrain.amount, t)
        return out
    }

    public static func blendPresetLayer(
        from base: PresetLayerValues,
        to target: PresetLayerValues,
        amount: Double
    ) -> PresetLayerValues {
        let t = min(max(amount, 0), 1)
        guard t > 0.001 else { return base }
        return PresetLayerValues(
            wb: WhiteBalanceSettings(temp: lerp(base.wb.temp, target.wb.temp, t), tint: lerp(base.wb.tint, target.wb.tint, t)),
            tone: blendTone(base.tone, target.tone, t),
            presence: blendPresence(base.presence, target.presence, t),
            toneCurve: blendToneCurve(base.toneCurve, target.toneCurve, t),
            hsl: blendHSL(base.hsl, target.hsl, t),
            colorGrading: blendGrading(base.colorGrading, target.colorGrading, t),
            detail: blendDetail(base.detail, target.detail, t),
            vignette: VignetteSettings(amount: lerp(base.vignette.amount, target.vignette.amount, t), midpoint: lerp(base.vignette.midpoint, target.vignette.midpoint, t), feather: lerp(base.vignette.feather, target.vignette.feather, t)),
            filmGrain: blendFilmGrain(base.filmGrain, target.filmGrain, t)
        )
    }

    private static func blendFilmGrain(_ base: FilmGrainSettings, _ target: FilmGrainSettings, _ t: Double) -> FilmGrainSettings {
        var out = base.amount > 0.001 && target.amount <= 0.001 ? base : target
        out.amount = lerp(base.amount, target.amount, t)
        return out
    }

    private static func copyGroup(_ group: RecipeGroup, from src: EditRecipe, into dst: inout EditRecipe) {
        switch group {
        case .whiteBalance:
            dst.wb = src.wb; dst.enabledSections.whiteBalance = src.enabledSections.whiteBalance
        case .tone:
            dst.tone = src.tone; dst.enabledSections.tone = src.enabledSections.tone
        case .presence:
            dst.presence = src.presence; dst.enabledSections.presence = src.enabledSections.presence
        case .toneCurve:
            dst.toneCurve = src.toneCurve; dst.enabledSections.toneCurve = src.enabledSections.toneCurve
        case .hsl:
            dst.hsl = src.hsl; dst.enabledSections.hsl = src.enabledSections.hsl
        case .colorGrading:
            dst.colorGrading = src.colorGrading; dst.enabledSections.colorGrading = src.enabledSections.colorGrading
        case .detail:
            dst.detail = src.detail; dst.enabledSections.detail = src.enabledSections.detail
        case .straighten:
            dst.geometry.straightenAngle = src.geometry.straightenAngle
            dst.enabledSections.straighten = src.enabledSections.straighten
        case .geometry:
            let keepAngle = dst.geometry.straightenAngle
            dst.geometry = src.geometry
            dst.geometry.straightenAngle = keepAngle
            dst.enabledSections.geometry = src.enabledSections.geometry
        case .masks:
            dst.masks = src.masks; dst.enabledSections.masks = src.enabledSections.masks
        case .vignette:
            dst.vignette = src.vignette; dst.enabledSections.vignette = src.enabledSections.vignette
        case .filmGrain:
            dst.filmGrain = src.filmGrain; dst.enabledSections.filmGrain = src.enabledSections.filmGrain
        case .printIntent:
            dst.printIntent = src.printIntent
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

    private static func blendToneCurve(_ a: ToneCurveSettings, _ b: ToneCurveSettings, _ t: Double) -> ToneCurveSettings {
        ToneCurveSettings(
            shadowsLift: lerp(a.shadowsLift, b.shadowsLift, t),
            darks: lerp(a.darks, b.darks, t),
            lights: lerp(a.lights, b.lights, t),
            highlightsLift: lerp(a.highlightsLift, b.highlightsLift, t),
            rgbPoints: t >= 0.5 ? b.rgbPoints : a.rgbPoints,
            redPoints: t >= 0.5 ? b.redPoints : a.redPoints,
            greenPoints: t >= 0.5 ? b.greenPoints : a.greenPoints,
            bluePoints: t >= 0.5 ? b.bluePoints : a.bluePoints
        )
    }

    private static func blendHSL(_ a: HSLSettings, _ b: HSLSettings, _ t: Double) -> HSLSettings {
        HSLSettings(
            red: blendBand(a.red, b.red, t),
            orange: blendBand(a.orange, b.orange, t),
            yellow: blendBand(a.yellow, b.yellow, t),
            green: blendBand(a.green, b.green, t),
            aqua: blendBand(a.aqua, b.aqua, t),
            blue: blendBand(a.blue, b.blue, t),
            purple: blendBand(a.purple, b.purple, t),
            magenta: blendBand(a.magenta, b.magenta, t)
        )
    }

    private static func blendBand(_ a: HSLBand, _ b: HSLBand, _ t: Double) -> HSLBand {
        HSLBand(hue: lerp(a.hue, b.hue, t), saturation: lerp(a.saturation, b.saturation, t), luminance: lerp(a.luminance, b.luminance, t))
    }

    private static func blendGrading(_ a: ColorGradingSettings, _ b: ColorGradingSettings, _ t: Double) -> ColorGradingSettings {
        ColorGradingSettings(
            shadows: blendWheel(a.shadows, b.shadows, t),
            midtones: blendWheel(a.midtones, b.midtones, t),
            highlights: blendWheel(a.highlights, b.highlights, t),
            global: blendWheel(a.global, b.global, t),
            balance: lerp(a.balance, b.balance, t),
            blending: lerp(a.blending, b.blending, t)
        )
    }

    private static func blendWheel(_ a: ColorWheel, _ b: ColorWheel, _ t: Double) -> ColorWheel {
        let hue = a.saturation < 0.01 ? b.hue : (b.saturation < 0.01 ? a.hue : lerp(a.hue, b.hue, t))
        return ColorWheel(hue: hue, saturation: lerp(a.saturation, b.saturation, t), luminance: lerp(a.luminance, b.luminance, t))
    }

    private static func blendDetail(_ a: DetailSettings, _ b: DetailSettings, _ t: Double) -> DetailSettings {
        DetailSettings(
            sharpening: lerp(a.sharpening, b.sharpening, t),
            luminanceNR: lerp(a.luminanceNR, b.luminanceNR, t),
            colorNR: lerp(a.colorNR, b.colorNR, t),
            deSmartphoneHalo: lerp(a.deSmartphoneHalo, b.deSmartphoneHalo, t)
        )
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }
}
