import CoreGraphics
import CoreImage
import DarkLabCore
import DarkLabRender
import Foundation

public enum SceneStatsExtractor {
    public static func extract(from cgImage: CGImage) -> SceneStats {
        let category = SceneClassifier.classify(cgImage)
        let ci = CIImage(cgImage: cgImage)
        let hist = HistogramCalculator.compute(ci)
        let total = max(hist.luminance.reduce(0, +), 1)
        let (meanLum, darkCount, brightCount, p05, p95) = analyzeBins(hist.luminance, total: total)
        let darkToneRatio = Double(darkCount) / Double(total)
        let brightToneRatio = Double(brightCount) / Double(total)
        let hasFaces = (category == .portrait || category == .group)
        let isBacklit = hasFaces && meanLum < 0.34 && hist.highlightClippedRatio > 0.03
        return SceneStats(
            category: isBacklit ? .backlit : category,
            meanLuminance: meanLum,
            highlightClippedRatio: hist.highlightClippedRatio,
            shadowClippedRatio: hist.shadowClippedRatio,
            dynamicRange: max(p95 - p05, 0.05),
            saturationMean: 0.38,
            warmthBias: 0.0,
            hasFaces: hasFaces,
            darkToneRatio: darkToneRatio,
            p05Luminance: p05,
            p95Luminance: p95,
            brightToneRatio: brightToneRatio
        )
    }

    private static func analyzeBins(_ bins: [Int], total: Int) -> (Double, Int, Int, Double, Double) {
        var sum = 0.0
        var darkCount = 0
        var brightCount = 0
        var cumulative = 0
        var p05 = 0.0
        var p95 = 1.0
        var foundP05 = false
        var foundP95 = false
        let p05Target = Int(Double(total) * 0.05)
        let p95Target = Int(Double(total) * 0.95)
        for (bin, count) in bins.enumerated() {
            let norm = Double(bin) / 255.0
            sum += norm * Double(count)
            if bin < 56 { darkCount += count }
            if bin >= 200 { brightCount += count }
            cumulative += count
            if !foundP05 && cumulative >= p05Target { p05 = norm; foundP05 = true }
            if !foundP95 && cumulative >= p95Target { p95 = norm; foundP95 = true }
        }
        return (sum / Double(total), darkCount, brightCount, p05, p95)
    }
}
