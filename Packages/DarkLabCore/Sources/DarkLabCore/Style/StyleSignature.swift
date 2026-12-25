import Foundation

public struct StyleSignature: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public var contrast: Double
    public var matteBlackLift: Double
    public var highlightsFade: Double
    public var vibrance: Double
    public var saturation: Double
    public var warmth: Double
    public var shadowsWheel: ColorWheel
    public var highlightsWheel: ColorWheel
    public var filmGrain: FilmGrainSettings

    public init(
        id: String,
        name: String,
        contrast: Double = 0.1,
        matteBlackLift: Double = 0.0,
        highlightsFade: Double = 0.0,
        vibrance: Double = 0.0,
        saturation: Double = 0.0,
        warmth: Double = 0.0,
        shadowsWheel: ColorWheel = ColorWheel(),
        highlightsWheel: ColorWheel = ColorWheel(),
        filmGrain: FilmGrainSettings = FilmGrainSettings()
    ) {
        self.id = id
        self.name = name
        self.contrast = contrast
        self.matteBlackLift = matteBlackLift
        self.highlightsFade = highlightsFade
        self.vibrance = vibrance
        self.saturation = saturation
        self.warmth = warmth
        self.shadowsWheel = shadowsWheel
        self.highlightsWheel = highlightsWheel
        self.filmGrain = filmGrain
    }
}
