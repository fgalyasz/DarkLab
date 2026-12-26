import Foundation

public struct FilmGrainPreset: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let settings: FilmGrainSettings

    public static let portra400Fine = FilmGrainPreset(
        id: "portra-400-fine",
        name: "Portra 400 Fine",
        settings: FilmGrainSettings(amount: 0.46, size: 0.36, roughness: 0.42, shadowWeight: 0.65, midtoneWeight: 1.0, highlightWeight: 0.25, chromaticity: 0.18)
    )

    public static let triX400 = FilmGrainPreset(
        id: "tri-x-400",
        name: "Tri-X 400 Classic",
        settings: FilmGrainSettings(amount: 0.76, size: 0.56, roughness: 0.72, shadowWeight: 0.90, midtoneWeight: 1.0, highlightWeight: 0.35, chromaticity: 0.0)
    )

    public static let cinestill800T = FilmGrainPreset(
        id: "cinestill-800t",
        name: "Cinestill 800T",
        settings: FilmGrainSettings(amount: 0.62, size: 0.48, roughness: 0.58, shadowWeight: 0.85, midtoneWeight: 1.0, highlightWeight: 0.32, chromaticity: 0.28)
    )

    public static let naturalSensor = FilmGrainPreset(
        id: "natural-sensor",
        name: "Natural Camera Sensor",
        settings: FilmGrainSettings(amount: 0.28, size: 0.28, roughness: 0.30, shadowWeight: 0.45, midtoneWeight: 0.85, highlightWeight: 0.15, chromaticity: 0.10)
    )

    public static let builtIn: [FilmGrainPreset] = [
        .naturalSensor,
        .portra400Fine,
        .triX400,
        .cinestill800T
    ]
}
