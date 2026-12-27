import Foundation

public struct BurstInput: Equatable, Sendable {
    public let id: String
    public let captureDate: Date
    public let featureVector: [Float]
    public let visualSignature: [Float]
    public let meanLuminance: Double

    public init(
        id: String,
        captureDate: Date,
        featureVector: [Float],
        visualSignature: [Float] = [],
        meanLuminance: Double = 0.5
    ) {
        self.id = id
        self.captureDate = captureDate
        self.featureVector = featureVector
        self.visualSignature = visualSignature
        self.meanLuminance = meanLuminance
    }
}

public enum BurstGrouper {
    public static func group(
        _ items: [BurstInput],
        maxGapSeconds: TimeInterval = 3.0,
        minSimilarity: Float = 0.88
    ) -> [[String]] {
        let sorted = items.sorted { $0.captureDate < $1.captureDate }
        var groups: [[BurstInput]] = []
        for item in sorted {
            if let lastGroup = groups.last, let prev = lastGroup.last,
               isSameBurst(prev, item, maxGapSeconds, minSimilarity) {
                groups[groups.count - 1].append(item)
            } else {
                groups.append([item])
            }
        }
        return groups.map { $0.map(\.id) }
    }

    public static func groupSimilar(
        _ items: [BurstInput],
        burstGapSeconds: TimeInterval = 5.0,
        burstSimilarity: Float = 0.86,
        duplicateSimilarity: Float = 0.95,
        signatureSimilarity: Float = 0.90
    ) -> [[String]] {
        let sorted = items.sorted { ($0.captureDate, $0.id) < ($1.captureDate, $1.id) }
        var clusters: [[BurstInput]] = []
        for item in sorted {
            if let idx = matchingClusterIndex(
                in: clusters,
                for: item,
                burstGap: burstGapSeconds,
                burstSim: burstSimilarity,
                dupSim: duplicateSimilarity,
                sigSim: signatureSimilarity
            ) {
                clusters[idx].append(item)
            } else {
                clusters.append([item])
            }
        }
        return clusters.map { $0.map(\.id) }
    }

    private static func matchingClusterIndex(
        in clusters: [[BurstInput]],
        for item: BurstInput,
        burstGap: TimeInterval,
        burstSim: Float,
        dupSim: Float,
        sigSim: Float
    ) -> Int? {
        clusters.indices.first { idx in
            matchesCluster(clusters[idx], item, burstGap: burstGap, burstSim: burstSim, dupSim: dupSim, sigSim: sigSim)
        }
    }

    private static func matchesCluster(
        _ cluster: [BurstInput],
        _ item: BurstInput,
        burstGap: TimeInterval,
        burstSim: Float,
        dupSim: Float,
        sigSim: Float
    ) -> Bool {
        guard let rep = cluster.first, let last = cluster.last else { return false }
        if isTimeIndependentDuplicate(rep, item, dupSim: dupSim, sigSim: sigSim) { return true }
        return isBurstMatch(rep, item, maxGap: burstGap, minSim: burstSim)
            || isBurstMatch(last, item, maxGap: burstGap, minSim: burstSim)
    }

    private static func isTimeIndependentDuplicate(
        _ a: BurstInput,
        _ b: BurstInput,
        dupSim: Float,
        sigSim: Float
    ) -> Bool {
        guard abs(a.meanLuminance - b.meanLuminance) <= 0.14 else { return false }
        return hasHighVectorSimilarity(a, b, featureThreshold: dupSim, signatureThreshold: sigSim)
    }

    private static func isBurstMatch(
        _ a: BurstInput,
        _ b: BurstInput,
        maxGap: TimeInterval,
        minSim: Float
    ) -> Bool {
        guard abs(b.captureDate.timeIntervalSince(a.captureDate)) <= maxGap else { return false }
        return hasHighVectorSimilarity(a, b, featureThreshold: minSim, signatureThreshold: 0.82)
    }

    private static func hasHighVectorSimilarity(
        _ a: BurstInput,
        _ b: BurstInput,
        featureThreshold: Float,
        signatureThreshold: Float
    ) -> Bool {
        let hasFeat = !a.featureVector.isEmpty && !b.featureVector.isEmpty
        let hasSig = !a.visualSignature.isEmpty && !b.visualSignature.isEmpty
        guard hasFeat || hasSig else { return false }
        if hasFeat {
            guard cosineSimilarity(a.featureVector, b.featureVector) >= featureThreshold else { return false }
            return !hasSig || cosineSimilarity(a.visualSignature, b.visualSignature) >= signatureThreshold
        }
        return cosineSimilarity(a.visualSignature, b.visualSignature) >= featureThreshold
    }

    private static func isSameBurst(
        _ a: BurstInput,
        _ b: BurstInput,
        _ maxGap: TimeInterval,
        _ minSim: Float
    ) -> Bool {
        guard abs(b.captureDate.timeIntervalSince(a.captureDate)) <= maxGap else { return false }
        if a.featureVector.isEmpty || b.featureVector.isEmpty { return true }
        return cosineSimilarity(a.featureVector, b.featureVector) >= minSim
    }

    public static func cosineSimilarity(_ a: [Float], _ b: [Float]) -> Float {
        let count = min(a.count, b.count)
        guard count > 0 else { return 0 }
        var dot: Float = 0
        var normA: Float = 0
        var normB: Float = 0
        for i in 0..<count {
            dot += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }
        let denom = sqrt(normA) * sqrt(normB)
        return denom > 0 ? dot / denom : 0
    }
}
