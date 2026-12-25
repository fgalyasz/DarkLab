import Foundation

public enum CuratedLooks {
    public static let vintageWarmFilm = StyleSignature(
        id: "vintage-warm-film",
        name: "Vintage Warm Film",
        contrast: 0.14,
        matteBlackLift: 0.08,
        highlightsFade: -0.06,
        vibrance: 0.08,
        saturation: -0.06,
        warmth: 350,
        shadowsWheel: ColorWheel(hue: 155, saturation: 0.16, luminance: 0),
        highlightsWheel: ColorWheel(hue: 42, saturation: 0.22, luminance: 0),
        filmGrain: FilmGrainPreset.portra400Fine.settings
    )

    public static let portraPastel = StyleSignature(
        id: "portra-pastel",
        name: "Portra Pastel",
        contrast: 0.06,
        matteBlackLift: 0.04,
        highlightsFade: -0.04,
        vibrance: 0.15,
        saturation: -0.04,
        warmth: 200,
        shadowsWheel: ColorWheel(hue: 35, saturation: 0.10, luminance: 0.02),
        highlightsWheel: ColorWheel(hue: 45, saturation: 0.14, luminance: 0),
        filmGrain: FilmGrainPreset.portra400Fine.settings
    )

    public static let kodakGold = StyleSignature(
        id: "kodak-gold",
        name: "Kodak Gold",
        contrast: 0.18,
        matteBlackLift: 0.03,
        highlightsFade: -0.02,
        vibrance: 0.18,
        saturation: 0.05,
        warmth: 450,
        shadowsWheel: ColorWheel(hue: 25, saturation: 0.14, luminance: 0),
        highlightsWheel: ColorWheel(hue: 48, saturation: 0.24, luminance: 0),
        filmGrain: FilmGrainPreset.cinestill800T.settings
    )

    public static let classicChrome = StyleSignature(
        id: "classic-chrome",
        name: "Classic Chrome",
        contrast: 0.22,
        matteBlackLift: 0.02,
        highlightsFade: -0.05,
        vibrance: -0.10,
        saturation: -0.15,
        warmth: -100,
        shadowsWheel: ColorWheel(hue: 210, saturation: 0.12, luminance: -0.03),
        highlightsWheel: ColorWheel(hue: 40, saturation: 0.10, luminance: 0),
        filmGrain: FilmGrainPreset.naturalSensor.settings
    )

    public static let nordicMatte = StyleSignature(
        id: "nordic-matte",
        name: "Nordic Matte",
        contrast: 0.08,
        matteBlackLift: 0.10,
        highlightsFade: -0.08,
        vibrance: -0.12,
        saturation: -0.18,
        warmth: -250,
        shadowsWheel: ColorWheel(hue: 205, saturation: 0.18, luminance: 0),
        highlightsWheel: ColorWheel(hue: 195, saturation: 0.08, luminance: 0),
        filmGrain: FilmGrainPreset.naturalSensor.settings
    )

    public static let editorialBW = StyleSignature(
        id: "editorial-bw",
        name: "Editorial B&W",
        contrast: 0.28,
        matteBlackLift: 0.04,
        highlightsFade: -0.04,
        vibrance: 0.0,
        saturation: -1.0,
        warmth: 0,
        shadowsWheel: ColorWheel(),
        highlightsWheel: ColorWheel(),
        filmGrain: FilmGrainPreset.triX400.settings
    )

    public static let cinematic = StyleSignature(
        id: "cinematic",
        name: "Cinematic Teal & Amber",
        contrast: 0.20,
        matteBlackLift: 0.05,
        highlightsFade: -0.05,
        vibrance: 0.10,
        saturation: -0.05,
        warmth: 150,
        shadowsWheel: ColorWheel(hue: 190, saturation: 0.25, luminance: 0),
        highlightsWheel: ColorWheel(hue: 38, saturation: 0.22, luminance: 0),
        filmGrain: FilmGrainPreset.cinestill800T.settings
    )

    public static let all: [StyleSignature] = [
        vintageWarmFilm,
        portraPastel,
        kodakGold,
        classicChrome,
        nordicMatte,
        editorialBW,
        cinematic
    ]
}
