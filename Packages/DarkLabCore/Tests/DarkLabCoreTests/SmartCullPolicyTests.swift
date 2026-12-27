import Foundation
import XCTest
@testable import DarkLabCore

final class SmartCullPolicyTests: XCTestCase {
    private func cleanMetrics(feature: [Float] = [1, 0, 0, 0], signature: [Float] = [1, 0, 0, 0]) -> PhotoQualityMetrics {
        PhotoQualityMetrics(
            sharpnessScore: 0.85, faceCount: 1, eyesOpenScore: 0.92, smileScore: 0.78,
            exposureScore: 0.88, framingScore: 0.84, featureVector: feature,
            shadowClippedRatio: 0.02, highlightClippedRatio: 0.01, meanLuminance: 0.48,
            contrastScore: 0.72, faceQualityScore: 0.85, visualSignature: signature
        )
    }

    func testStrictModeRejectsEveryIndividualDefectType() {
        let now = Date()
        var blur = cleanMetrics(); blur.sharpnessScore = 0.25
        var eyes = cleanMetrics(); eyes.eyesOpenScore = 0.40
        var under = cleanMetrics(); under.shadowClippedRatio = 0.30; under.meanLuminance = 0.10
        var over = cleanMetrics(); over.highlightClippedRatio = 0.25; over.meanLuminance = 0.92
        var flat = cleanMetrics(); flat.contrastScore = 0.15
        var framing = cleanMetrics(); framing.framingScore = 0.30
        var faceQ = cleanMetrics(); faceQ.faceQualityScore = 0.25
        var lowScore = cleanMetrics(); lowScore.sharpnessScore = 0.40; lowScore.exposureScore = 0.56; lowScore.framingScore = 0.49; lowScore.eyesOpenScore = 0.56; lowScore.faceQualityScore = 0.43; lowScore.smileScore = 0.10

        let inputs = [
            CullInput(id: "clean", captureDate: now, metrics: cleanMetrics(feature: [1, 0, 0, 0])),
            CullInput(id: "blur", captureDate: now.addingTimeInterval(20), metrics: blur),
            CullInput(id: "eyes", captureDate: now.addingTimeInterval(40), metrics: eyes),
            CullInput(id: "under", captureDate: now.addingTimeInterval(60), metrics: under),
            CullInput(id: "over", captureDate: now.addingTimeInterval(80), metrics: over),
            CullInput(id: "flat", captureDate: now.addingTimeInterval(100), metrics: flat),
            CullInput(id: "frame", captureDate: now.addingTimeInterval(120), metrics: framing),
            CullInput(id: "faceq", captureDate: now.addingTimeInterval(140), metrics: faceQ),
            CullInput(id: "low", captureDate: now.addingTimeInterval(160), metrics: lowScore)
        ]
        let byId = Dictionary(uniqueKeysWithValues: CullScorer.rank(inputs, mode: .strict).map { ($0.id, $0) })
        XCTAssertEqual(byId["clean"]?.decision, .keep)
        XCTAssertTrue(byId["clean"]?.defectFlags.isEmpty == true)
        XCTAssertEqual(byId["blur"]?.decision, .reject)
        XCTAssertTrue(byId["blur"]?.defectFlags.contains(.outOfFocus) == true)
        XCTAssertTrue(byId["eyes"]?.defectFlags.contains(.eyesClosed) == true)
        XCTAssertTrue(byId["under"]?.defectFlags.contains(.underexposed) == true)
        XCTAssertTrue(byId["over"]?.defectFlags.contains(.overexposed) == true)
        XCTAssertTrue(byId["flat"]?.defectFlags.contains(.lowContrast) == true)
        XCTAssertTrue(byId["frame"]?.defectFlags.contains(.poorFraming) == true)
        XCTAssertTrue(byId["faceq"]?.defectFlags.contains(.poorFaceQuality) == true)
        XCTAssertTrue(byId["low"]?.defectFlags.contains(.lowOverallQuality) == true)
    }

    func testStrictModeRejectsAllInGroupWhenAllHaveDefects() {
        let now = Date()
        var m1 = cleanMetrics(feature: [1, 0, 0], signature: [1, 0, 0]); m1.sharpnessScore = 0.28
        var m2 = cleanMetrics(feature: [0.99, 0.05, 0], signature: [0.99, 0.04, 0]); m2.eyesOpenScore = 0.40
        let results = CullScorer.rank([
            CullInput(id: "g1", captureDate: now, metrics: m1),
            CullInput(id: "g2", captureDate: now.addingTimeInterval(1), metrics: m2)
        ], mode: .strict)
        XCTAssertTrue(results.allSatisfy { $0.decision == .reject })
        XCTAssertTrue(results.allSatisfy { !$0.isBurstWinner })
    }

    func testPermissiveModeKeepsMildlyImperfectSingletonsRejectsSevereAndKeepsOnlyOnePerGroup() {
        let now = Date()
        var mild = cleanMetrics(feature: [0, 1, 0], signature: [0, 1, 0])
        mild.sharpnessScore = 0.30
        var severe = cleanMetrics(feature: [0, 0, 1], signature: [0, 0, 1])
        severe.sharpnessScore = 0.08

        var dupBest = cleanMetrics(feature: [1, 0, 0], signature: [1, 0, 0])
        dupBest.sharpnessScore = 0.88
        var dupMid = cleanMetrics(feature: [0.99, 0.03, 0], signature: [0.99, 0.02, 0])
        dupMid.sharpnessScore = 0.74
        var dupSoft = cleanMetrics(feature: [0.98, 0.05, 0], signature: [0.98, 0.04, 0])
        dupSoft.sharpnessScore = 0.32

        let results = CullScorer.rank([
            CullInput(id: "mild", captureDate: now.addingTimeInterval(100), metrics: mild),
            CullInput(id: "severe", captureDate: now.addingTimeInterval(200), metrics: severe),
            CullInput(id: "dupMid", captureDate: now, metrics: dupMid),
            CullInput(id: "dupBest", captureDate: now.addingTimeInterval(1), metrics: dupBest),
            CullInput(id: "dupSoft", captureDate: now.addingTimeInterval(2), metrics: dupSoft)
        ], mode: .permissive)
        let byId = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })

        XCTAssertEqual(byId["mild"]?.decision, .keep)
        XCTAssertTrue(byId["mild"]?.warningFlags.contains(.outOfFocus) == true)
        XCTAssertEqual(byId["severe"]?.decision, .reject)
        XCTAssertTrue(byId["severe"]?.defectFlags.contains(.outOfFocus) == true)

        XCTAssertEqual(byId["dupBest"]?.decision, .keep)
        XCTAssertTrue(byId["dupBest"]?.isBurstWinner == true)
        XCTAssertEqual(byId["dupMid"]?.decision, .reject)
        XCTAssertTrue(byId["dupMid"]?.defectFlags.contains(.duplicateNotBest) == true)
        XCTAssertEqual(byId["dupMid"]?.duplicateOfId, "dupBest")
        XCTAssertEqual(byId["dupSoft"]?.decision, .reject)
        XCTAssertTrue(byId["dupSoft"]?.defectFlags.contains(.duplicateNotBest) == true)
    }

    func testTimeIndependentDuplicateClusteringAndDistinctSeparation() {
        let t0 = Date()
        let a1 = BurstInput(id: "A1", captureDate: t0, featureVector: [1, 0, 0], visualSignature: [1, 0, 0], meanLuminance: 0.5)
        let b1 = BurstInput(id: "B1", captureDate: t0.addingTimeInterval(0.5), featureVector: [0, 1, 0], visualSignature: [0, 1, 0], meanLuminance: 0.5)
        let a2 = BurstInput(id: "A2", captureDate: t0.addingTimeInterval(7200), featureVector: [0.99, 0.02, 0], visualSignature: [0.99, 0.02, 0], meanLuminance: 0.51)
        let groups = BurstGrouper.groupSimilar([a1, b1, a2])
        XCTAssertEqual(groups.count, 2)
        XCTAssertTrue(groups.contains(["A1", "A2"]))
        XCTAssertTrue(groups.contains(["B1"]))
    }

    func testCullSummaryAnd500PhotoPerformance() {
        let now = Date()
        let inputs: [CullInput] = (0..<500).map { i in
            var m = cleanMetrics(feature: [Float(i % 20 == 0 ? 1 : 0), Float(i % 20 == 1 ? 1 : 0), 1], signature: [Float(i % 20), 1, 0])
            if i % 15 == 0 { m.sharpnessScore = 0.2 }
            return CullInput(id: "p-\(i)", captureDate: now.addingTimeInterval(Double(i) * 10), metrics: m)
        }
        let t0 = CFAbsoluteTimeGetCurrent()
        let strict = CullScorer.rank(inputs, mode: .strict)
        let permissive = CullScorer.rank(inputs, mode: .permissive)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        XCTAssertEqual(strict.count, 500)
        XCTAssertEqual(permissive.count, 500)
        XCTAssertLessThan(elapsedMs, 100.0)

        let summary = CullSummary.summarize(strict)
        XCTAssertEqual(summary.totalCount, 500)
        XCTAssertEqual(summary.keptCount + summary.rejectedCount, 500)
    }
}
