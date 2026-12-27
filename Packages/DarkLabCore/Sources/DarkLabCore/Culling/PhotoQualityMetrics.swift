import Foundation

public struct PhotoQualityMetrics: Codable, Equatable, Sendable {
    public var sharpnessScore: Double
    public var faceCount: Int
    public var eyesOpenScore: Double
    public var smileScore: Double
    public var exposureScore: Double
    public var framingScore: Double
    public var featureVector: [Float]
    public var shadowClippedRatio: Double
    public var highlightClippedRatio: Double
    public var meanLuminance: Double
    public var contrastScore: Double
    public var faceQualityScore: Double
    public var visualSignature: [Float]

    public init(
        sharpnessScore: Double = 0.5,
        faceCount: Int = 0,
        eyesOpenScore: Double = 1.0,
        smileScore: Double = 0.5,
        exposureScore: Double = 0.7,
        framingScore: Double = 0.6,
        featureVector: [Float] = [],
        shadowClippedRatio: Double = 0.0,
        highlightClippedRatio: Double = 0.0,
        meanLuminance: Double = 0.5,
        contrastScore: Double = 0.6,
        faceQualityScore: Double = 0.75,
        visualSignature: [Float] = []
    ) {
        self.sharpnessScore = sharpnessScore
        self.faceCount = faceCount
        self.eyesOpenScore = eyesOpenScore
        self.smileScore = smileScore
        self.exposureScore = exposureScore
        self.framingScore = framingScore
        self.featureVector = featureVector
        self.shadowClippedRatio = shadowClippedRatio
        self.highlightClippedRatio = highlightClippedRatio
        self.meanLuminance = meanLuminance
        self.contrastScore = contrastScore
        self.faceQualityScore = faceQualityScore
        self.visualSignature = visualSignature
    }
}

public enum CullDecision: String, Codable, Equatable, Sendable {
    case keep
    case maybe
    case reject
}

public enum CullStrictnessMode: String, CaseIterable, Codable, Equatable, Sendable {
    case strict
    case permissive

    public var title: String {
        self == .strict ? "Strict" : "Permissive"
    }

    public var summary: String {
        if self == .strict {
            return "Filters out every defective, blurry, poorly exposed, or duplicate photo."
        }
        return "Keeps usable photos with minor flaws, but strictly keeps only the best per similar group."
    }
}

public enum CullDefectFlag: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case outOfFocus
    case eyesClosed
    case underexposed
    case overexposed
    case lowContrast
    case poorFraming
    case poorFaceQuality
    case lowOverallQuality
    case duplicateNotBest

    public var label: String {
        switch self {
        case .outOfFocus: return "Out of focus"
        case .eyesClosed: return "Eyes closed"
        case .underexposed: return "Underexposed"
        case .overexposed: return "Overexposed"
        case .lowContrast: return "Low contrast"
        case .poorFraming: return "Poor framing"
        case .poorFaceQuality: return "Poor face quality"
        case .lowOverallQuality: return "Low quality"
        case .duplicateNotBest: return "Duplicate of best"
        }
    }
}

public enum CullScope: String, CaseIterable, Equatable, Sendable {
    case selected
    case all
}

public enum LibraryCullFilter: String, CaseIterable, Equatable, Sendable {
    case all
    case kept
    case rejected

    public var title: String {
        switch self {
        case .all: return "All"
        case .kept: return "Kept"
        case .rejected: return "Filtered Out"
        }
    }
}
