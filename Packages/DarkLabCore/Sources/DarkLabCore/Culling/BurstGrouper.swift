import Foundation

public struct BurstInput: Equatable, Sendable {
    public let id: String
    public let captureDate: Date
    public let featureVector: [Float]

    public init(id: String, captureDate: Date, featureVector: [Float]) {
        self.id = id
        self.captureDate = captureDate
        self.featureVector = featureVector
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
