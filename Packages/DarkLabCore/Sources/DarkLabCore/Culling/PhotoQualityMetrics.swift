import Foundation

public struct PhotoQualityMetrics: Codable, Equatable, Sendable {
    public var sharpnessScore: Double
    public var faceCount: Int
    public var eyesOpenScore: Double
    public var smileScore: Double
    public var exposureScore: Double
    public var framingScore: Double
    public var featureVector: [Float]

    public init(
        sharpnessScore: Double = 0.5,
        faceCount: Int = 0,
        eyesOpenScore: Double = 1.0,
        smileScore: Double = 0.5,
        exposureScore: Double = 0.7,
        framingScore: Double = 0.6,
        featureVector: [Float] = []
    ) {
        self.sharpnessScore = sharpnessScore
        self.faceCount = faceCount
        self.eyesOpenScore = eyesOpenScore
        self.smileScore = smileScore
        self.exposureScore = exposureScore
        self.framingScore = framingScore
        self.featureVector = featureVector
    }
}

public enum CullDecision: String, Codable, Equatable, Sendable {
    case keep
    case maybe
    case reject
}
