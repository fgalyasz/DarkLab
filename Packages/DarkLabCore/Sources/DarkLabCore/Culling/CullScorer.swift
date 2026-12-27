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
    public let defectFlags: [CullDefectFlag]
    public let warningFlags: [CullDefectFlag]
    public let groupSize: Int
    public let duplicateOfId: String?
    public let mode: CullStrictnessMode

    public init(
        id: String,
        score: Double,
        decision: CullDecision,
        burstGroupIndex: Int,
        isBurstWinner: Bool,
        defectReason: String?,
        defectFlags: [CullDefectFlag] = [],
        warningFlags: [CullDefectFlag] = [],
        groupSize: Int = 1,
        duplicateOfId: String? = nil,
        mode: CullStrictnessMode = .strict
    ) {
        self.id = id
        self.score = score
        self.decision = decision
        self.burstGroupIndex = burstGroupIndex
        self.isBurstWinner = isBurstWinner
        self.defectReason = defectReason
        self.defectFlags = defectFlags
        self.warningFlags = warningFlags
        self.groupSize = groupSize
        self.duplicateOfId = duplicateOfId
        self.mode = mode
    }
}

private struct EvaluatedCandidate {
    let id: String
    let score: Double
    let primaryFlags: [CullDefectFlag]
    let warningFlags: [CullDefectFlag]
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

    public static func rank(
        _ items: [CullInput],
        mode: CullStrictnessMode,
        weights: CullWeights = CullWeights()
    ) -> [CullResult] {
        let burstInputs = items.map {
            BurstInput(
                id: $0.id,
                captureDate: $0.captureDate,
                featureVector: $0.metrics.featureVector,
                visualSignature: $0.metrics.visualSignature,
                meanLuminance: $0.metrics.meanLuminance
            )
        }
        let groups = BurstGrouper.groupSimilar(burstInputs)
        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let results = groups.enumerated().flatMap { gIdx, groupIds in
            scoreGroupWithPolicy(groupIds, byId: byId, groupIndex: gIdx, mode: mode, weights: weights)
        }
        return results.sorted { ($0.score, $1.id) > ($1.score, $0.id) }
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

    private static func scoreGroupWithPolicy(
        _ ids: [String],
        byId: [String: CullInput],
        groupIndex: Int,
        mode: CullStrictnessMode,
        weights: CullWeights
    ) -> [CullResult] {
        let candidates = ids.compactMap { id -> EvaluatedCandidate? in
            guard let item = byId[id] else { return nil }
            return evaluateCandidate(item, mode: mode, weights: weights)
        }
        if mode == .strict {
            return buildStrictResults(candidates, groupIndex: groupIndex)
        }
        return buildPermissiveResults(candidates, groupIndex: groupIndex)
    }

    private static func evaluateCandidate(
        _ item: CullInput,
        mode: CullStrictnessMode,
        weights: CullWeights
    ) -> EvaluatedCandidate {
        let score = weightedScore(item.metrics, weights)
        let strictFlags = CullDefectEvaluator.defects(item.metrics, score: score, thresholds: .strict)
        if mode == .strict {
            return EvaluatedCandidate(id: item.id, score: score, primaryFlags: strictFlags, warningFlags: [])
        }
        let severe = CullDefectEvaluator.defects(item.metrics, score: score, thresholds: .permissiveSevere)
        let warnings = strictFlags.filter { !severe.contains($0) }
        return EvaluatedCandidate(id: item.id, score: score, primaryFlags: severe, warningFlags: warnings)
    }

    private static func buildStrictResults(_ candidates: [EvaluatedCandidate], groupIndex: Int) -> [CullResult] {
        let winnerId = candidates
            .filter { $0.primaryFlags.isEmpty }
            .max(by: { ($0.score, $1.id) < ($1.score, $0.id) })?.id
        return candidates.map { cand in
            makeStrictResult(cand, winnerId: winnerId, groupIndex: groupIndex, groupSize: candidates.count)
        }
    }

    private static func makeStrictResult(
        _ cand: EvaluatedCandidate,
        winnerId: String?,
        groupIndex: Int,
        groupSize: Int
    ) -> CullResult {
        let isWinner = (cand.id == winnerId)
        let decision: CullDecision = isWinner ? .keep : .reject
        var flags = cand.primaryFlags
        if !isWinner && groupSize > 1 && winnerId != nil && !flags.contains(.duplicateNotBest) {
            flags.append(.duplicateNotBest)
        }
        let dupOf = (!isWinner && groupSize > 1) ? winnerId : nil
        return CullResult(
            id: cand.id, score: cand.score, decision: decision, burstGroupIndex: groupIndex,
            isBurstWinner: isWinner, defectReason: isWinner ? nil : flags.first?.label,
            defectFlags: isWinner ? [] : flags, warningFlags: [],
            groupSize: groupSize, duplicateOfId: dupOf, mode: .strict
        )
    }

    private static func buildPermissiveResults(_ candidates: [EvaluatedCandidate], groupIndex: Int) -> [CullResult] {
        let ranked = candidates.sorted {
            ($0.primaryFlags.count, $0.warningFlags.count, -$0.score, $0.id)
                < ($1.primaryFlags.count, $1.warningFlags.count, -$1.score, $1.id)
        }
        let bestId = ranked.first?.id
        return ranked.enumerated().map { idx, cand in
            makePermissiveResult(cand, rankIndex: idx, bestId: bestId, groupIndex: groupIndex, groupSize: ranked.count)
        }
    }

    private static func makePermissiveResult(
        _ cand: EvaluatedCandidate,
        rankIndex: Int,
        bestId: String?,
        groupIndex: Int,
        groupSize: Int
    ) -> CullResult {
        let isBest = (rankIndex == 0)
        let isKeep = isBest && cand.primaryFlags.isEmpty
        var flags = cand.primaryFlags
        if !isBest && groupSize > 1 { flags.append(.duplicateNotBest) }
        return CullResult(
            id: cand.id, score: cand.score, decision: isKeep ? .keep : .reject,
            burstGroupIndex: groupIndex, isBurstWinner: isKeep && groupSize > 1,
            defectReason: isKeep ? nil : flags.first?.label,
            defectFlags: isKeep ? [] : flags, warningFlags: cand.warningFlags,
            groupSize: groupSize, duplicateOfId: isBest ? nil : bestId, mode: .permissive
        )
    }

    private static func weightedScore(_ m: PhotoQualityMetrics, _ w: CullWeights) -> Double {
        let eyeFactor = m.faceCount > 0 ? (m.eyesOpenScore * 0.75 + m.faceQualityScore * 0.25) : 0.75
        let smileFactor = m.faceCount > 0 ? m.smileScore : 0.50
        let exposureFactor = m.exposureScore * 0.80 + m.contrastScore * 0.20
        let sumW = max(w.sharpness + w.eyesOpen + w.smile + w.exposure + w.framing, 0.001)
        let raw = m.sharpnessScore * w.sharpness + eyeFactor * w.eyesOpen + smileFactor * w.smile
            + exposureFactor * w.exposure + m.framingScore * w.framing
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
