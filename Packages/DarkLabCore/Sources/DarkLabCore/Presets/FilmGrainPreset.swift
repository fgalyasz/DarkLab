import Foundation

public struct FilmGrainPreset: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let settings: FilmGrainSettings

    public static let portra400Fine = FilmGrainPreset(
        id: "portra-400-fine",
        name: "Portra 400 Fine",
        settings: FilmGrainSettings(amount: 0.28, size: 0.30, roughness: 0.35, shadowWeight: 0.55, midtoneWeight: 1.0, highlightWeight: 0.20, chromaticity: 0.12)
    )

    public static let triX400 = FilmGrainPreset(
        id: "tri-x-400",
        name: "Tri-X 400 Classic",
        settings: FilmGrainSettings(amount: 0.52, size: 0.50, roughness: 0.65, shadowWeight: 0.85, midtoneWeight: 1.0, highlightWeight: 0.30, chromaticity: 0.0)
    )

    public static let cinestill800T = FilmGrainPreset(
        id: "cinestill-800t",
        name: "Cinestill 800T",
        settings: FilmGrainSettings(amount: 0.42, size: 0.45, roughness: 0.55, shadowWeight: 0.80, midtoneWeight: 0.95, highlightWeight: 0.25, chromaticity: 0.22)
    )

    public static let naturalSensor = FilmGrainPreset(
        id: "natural-sensor",
        name: "Natural Camera Sensor",
        settings: FilmGrainSettings(amount: 0.16, size: 0.22, roughness: 0.25, shadowWeight: 0.45, midtoneWeight: 0.70, highlightWeight: 0.10, chromaticity: 0.08)
    )

    public static let builtIn: [FilmGrainPreset] = [
        .naturalSensor,
        .portra400Fine,
        .triX400,
        .cinestill800T
    ]
}
