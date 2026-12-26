import Foundation

public struct FilmGrainPreset: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let settings: FilmGrainSettings

    public static let portra400Fine = FilmGrainPreset(
        id: "portra-400-fine",
        name: "Portra 400 Fine",
        settings: FilmGrainSettings(amount: 0.42, size: 0.32, roughness: 0.38, shadowWeight: 0.60, midtoneWeight: 1.0, highlightWeight: 0.22, chromaticity: 0.14)
    )

    public static let triX400 = FilmGrainPreset(
        id: "tri-x-400",
        name: "Tri-X 400 Classic",
        settings: FilmGrainSettings(amount: 0.70, size: 0.52, roughness: 0.66, shadowWeight: 0.88, midtoneWeight: 1.0, highlightWeight: 0.32, chromaticity: 0.0)
    )

    public static let cinestill800T = FilmGrainPreset(
        id: "cinestill-800t",
        name: "Cinestill 800T",
        settings: FilmGrainSettings(amount: 0.56, size: 0.44, roughness: 0.54, shadowWeight: 0.80, midtoneWeight: 1.0, highlightWeight: 0.28, chromaticity: 0.22)
    )

    public static let naturalSensor = FilmGrainPreset(
        id: "natural-sensor",
        name: "Natural Camera Sensor",
        settings: FilmGrainSettings(amount: 0.24, size: 0.24, roughness: 0.28, shadowWeight: 0.45, midtoneWeight: 0.80, highlightWeight: 0.12, chromaticity: 0.08)
    )

    public static let builtIn: [FilmGrainPreset] = [
        .naturalSensor,
        .portra400Fine,
        .triX400,
        .cinestill800T
    ]
}
