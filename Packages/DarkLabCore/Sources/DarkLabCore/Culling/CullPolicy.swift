import Foundation

public struct CullPolicyThresholds: Codable, Equatable, Sendable {
    public var minSharpness: Double
    public var minEyesOpen: Double
    public var maxShadowClipped: Double
    public var minMeanLuminance: Double
    public var maxHighlightClipped: Double
    public var maxMeanLuminance: Double
    public var minExposureScore: Double
    public var minContrastScore: Double
    public var minFramingScore: Double
    public var minFaceQuality: Double
    public var minCompositeScore: Double

    public init(
        minSharpness: Double,
        minEyesOpen: Double,
        maxShadowClipped: Double,
        minMeanLuminance: Double,
        maxHighlightClipped: Double,
        maxMeanLuminance: Double,
        minExposureScore: Double,
        minContrastScore: Double,
        minFramingScore: Double,
        minFaceQuality: Double,
        minCompositeScore: Double
    ) {
        self.minSharpness = minSharpness
        self.minEyesOpen = minEyesOpen
        self.maxShadowClipped = maxShadowClipped
        self.minMeanLuminance = minMeanLuminance
        self.maxHighlightClipped = maxHighlightClipped
        self.maxMeanLuminance = maxMeanLuminance
        self.minExposureScore = minExposureScore
        self.minContrastScore = minContrastScore
        self.minFramingScore = minFramingScore
        self.minFaceQuality = minFaceQuality
        self.minCompositeScore = minCompositeScore
    }

    public static let strict = CullPolicyThresholds(
        minSharpness: 0.38,
        minEyesOpen: 0.55,
        maxShadowClipped: 0.18,
        minMeanLuminance: 0.14,
        maxHighlightClipped: 0.15,
        maxMeanLuminance: 0.88,
        minExposureScore: 0.55,
        minContrastScore: 0.22,
        minFramingScore: 0.48,
        minFaceQuality: 0.42,
        minCompositeScore: 0.62
    )

    public static let permissiveSevere = CullPolicyThresholds(
        minSharpness: 0.14,
        minEyesOpen: 0.22,
        maxShadowClipped: 0.45,
        minMeanLuminance: 0.06,
        maxHighlightClipped: 0.40,
        maxMeanLuminance: 0.95,
        minExposureScore: 0.25,
        minContrastScore: 0.08,
        minFramingScore: 0.0,
        minFaceQuality: 0.0,
        minCompositeScore: 0.30
    )
}

public struct CullSummary: Equatable, Sendable {
    public let totalCount: Int
    public let keptCount: Int
    public let rejectedCount: Int
    public let duplicateRejectedCount: Int
    public let qualityRejectedCount: Int
    public let similarityGroupCount: Int

    public init(
        totalCount: Int,
        keptCount: Int,
        rejectedCount: Int,
        duplicateRejectedCount: Int,
        qualityRejectedCount: Int,
        similarityGroupCount: Int
    ) {
        self.totalCount = totalCount
        self.keptCount = keptCount
        self.rejectedCount = rejectedCount
        self.duplicateRejectedCount = duplicateRejectedCount
        self.qualityRejectedCount = qualityRejectedCount
        self.similarityGroupCount = similarityGroupCount
    }

    public static func summarize(_ results: [CullResult]) -> CullSummary {
        let kept = results.filter { $0.decision == .keep }.count
        let rejected = results.filter { $0.decision == .reject }
        let dupRejected = rejected.filter { $0.defectFlags.contains(.duplicateNotBest) }.count
        let qualityRejected = rejected.filter { $0.defectFlags.contains { $0 != .duplicateNotBest } }.count
        let groups = Set(results.filter { $0.groupSize > 1 }.map(\.burstGroupIndex)).count
        return CullSummary(
            totalCount: results.count,
            keptCount: kept,
            rejectedCount: rejected.count,
            duplicateRejectedCount: dupRejected,
            qualityRejectedCount: qualityRejected,
            similarityGroupCount: groups
        )
    }
}

public enum CullDefectEvaluator {
    public static func defects(
        _ m: PhotoQualityMetrics,
        score: Double,
        thresholds t: CullPolicyThresholds
    ) -> [CullDefectFlag] {
        var flags: [CullDefectFlag] = []
        appendFocusAndFaceDefects(m, thresholds: t, into: &flags)
        appendExposureDefects(m, thresholds: t, into: &flags)
        appendQualityDefects(m, score: score, thresholds: t, into: &flags)
        return flags
    }

    private static func appendFocusAndFaceDefects(
        _ m: PhotoQualityMetrics,
        thresholds t: CullPolicyThresholds,
        into flags: inout [CullDefectFlag]
    ) {
        if m.sharpnessScore < t.minSharpness { flags.append(.outOfFocus) }
        if m.faceCount > 0 && m.eyesOpenScore < t.minEyesOpen { flags.append(.eyesClosed) }
        if m.faceCount > 0 && m.faceQualityScore < t.minFaceQuality { flags.append(.poorFaceQuality) }
    }

    private static func appendExposureDefects(
        _ m: PhotoQualityMetrics,
        thresholds t: CullPolicyThresholds,
        into flags: inout [CullDefectFlag]
    ) {
        let under = m.shadowClippedRatio > t.maxShadowClipped || m.meanLuminance < t.minMeanLuminance
        let over = m.highlightClippedRatio > t.maxHighlightClipped || m.meanLuminance > t.maxMeanLuminance
        if under { flags.append(.underexposed) }
        if over { flags.append(.overexposed) }
        if !under && !over && m.exposureScore < t.minExposureScore {
            flags.append(m.meanLuminance < 0.5 ? .underexposed : .overexposed)
        }
    }

    private static func appendQualityDefects(
        _ m: PhotoQualityMetrics,
        score: Double,
        thresholds t: CullPolicyThresholds,
        into flags: inout [CullDefectFlag]
    ) {
        if m.contrastScore < t.minContrastScore { flags.append(.lowContrast) }
        if m.framingScore < t.minFramingScore { flags.append(.poorFraming) }
        if score < t.minCompositeScore { flags.append(.lowOverallQuality) }
    }
}
