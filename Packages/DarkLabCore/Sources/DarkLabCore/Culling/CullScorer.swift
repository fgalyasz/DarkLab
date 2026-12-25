import Foundation

public struct CullWeights: Codable, Equatable, Sendable {
    public var sharpness: Double
    public var eyesOpen: Double
    public var smile: Double
    public var exposure: Double
    public var framing: Double
    public var rejectBlurredBelow: Double
    public var rejectClosedEyesBelow: Double

    public init(
        sharpness: Double = 0.35,
        eyesOpen: Double = 0.25,
        smile: Double = 0.10,
        exposure: Double = 0.15,
        framing: Double = 0.15,
        rejectBlurredBelow: Double = 0.20,
        rejectClosedEyesBelow: Double = 0.35
    ) {
        self.sharpness = sharpness
        self.eyesOpen = eyesOpen
        self.smile = smile
        self.exposure = exposure
        self.framing = framing
        self.rejectBlurredBelow = rejectBlurredBelow
        self.rejectClosedEyesBelow = rejectClosedEyesBelow
    }
}

public struct CullInput: Equatable, Sendable {
    public let id: String
    public let captureDate: Date
    public let metrics: PhotoQualityMetrics

    public init(id: String, captureDate: Date = Date(), metrics: PhotoQualityMetrics) {
        self.id = id
        self.captureDate = captureDate
        self.metrics = metrics
    }
}

public struct CullResult: Equatable, Sendable, Identifiable {
    public let id: String
    public let score: Double
    public let decision: CullDecision
    public let burstGroupIndex: Int
    public let isBurstWinner: Bool
    public let defectReason: String?

    public init(
        id: String,
        score: Double,
        decision: CullDecision,
        burstGroupIndex: Int,
        isBurstWinner: Bool,
        defectReason: String?
    ) {
        self.id = id
        self.score = score
        self.decision = decision
        self.burstGroupIndex = burstGroupIndex
        self.isBurstWinner = isBurstWinner
        self.defectReason = defectReason
    }
}

public enum CullScorer {
    public static func rank(_ items: [CullInput], weights: CullWeights = CullWeights()) -> [CullResult] {
        let burstInputs = items.map { BurstInput(id: $0.id, captureDate: $0.captureDate, featureVector: $0.metrics.featureVector) }
        let groups = BurstGrouper.group(burstInputs)
        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var results: [CullResult] = []
        for (gIdx, groupIds) in groups.enumerated() {
            results.append(contentsOf: scoreGroup(groupIds, byId: byId, groupIndex: gIdx, weights: weights))
        }
        return results.sorted { $0.score > $1.score }
    }

    private static func scoreGroup(
        _ ids: [String],
        byId: [String: CullInput],
        groupIndex: Int,
        weights: CullWeights
    ) -> [CullResult] {
        let scored = ids.compactMap { id -> (String, Double, String?)? in
            guard let item = byId[id] else { return nil }
            return (id, weightedScore(item.metrics, weights), defect(item.metrics, weights))
        }
        let winnerId = scored.filter { $0.2 == nil }.max(by: { $0.1 < $1.1 })?.0 ?? scored.max(by: { $0.1 < $1.1 })?.0
        return scored.map { id, score, reason in
            let isWinner = (id == winnerId)
            let decision = decide(score: score, reason: reason, isWinner: isWinner, groupSize: ids.count)
            return CullResult(id: id, score: score, decision: decision, burstGroupIndex: groupIndex, isBurstWinner: isWinner, defectReason: reason)
        }
    }

    private static func weightedScore(_ m: PhotoQualityMetrics, _ w: CullWeights) -> Double {
        let eyeFactor = m.faceCount > 0 ? m.eyesOpenScore : 0.75
        let smileFactor = m.faceCount > 0 ? m.smileScore : 0.50
        let sumW = max(w.sharpness + w.eyesOpen + w.smile + w.exposure + w.framing, 0.001)
        let raw = m.sharpnessScore * w.sharpness
            + eyeFactor * w.eyesOpen
            + smileFactor * w.smile
            + m.exposureScore * w.exposure
            + m.framingScore * w.framing
        return min(max(raw / sumW, 0), 1)
    }

    private static func defect(_ m: PhotoQualityMetrics, _ w: CullWeights) -> String? {
        if m.sharpnessScore < w.rejectBlurredBelow { return "Out of focus" }
        if m.faceCount > 0 && m.eyesOpenScore < w.rejectClosedEyesBelow { return "Eyes closed" }
        return nil
    }

    private static func decide(score: Double, reason: String?, isWinner: Bool, groupSize: Int) -> CullDecision {
        if reason != nil { return .reject }
        if groupSize > 1 && !isWinner { return .maybe }
        if score >= 0.60 || (groupSize > 1 && isWinner) { return .keep }
        return score >= 0.40 ? .maybe : .reject
    }
}
