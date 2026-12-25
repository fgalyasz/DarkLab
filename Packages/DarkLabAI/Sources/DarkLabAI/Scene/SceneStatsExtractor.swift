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
        var sum = 0.0
        for (bin, count) in hist.luminance.enumerated() {
            sum += (Double(bin) / 255.0) * Double(count)
        }
        let meanLum = sum / Double(total)
        let hasFaces = (category == .portrait || category == .group)
        let isBacklit = hasFaces && meanLum < 0.34 && hist.highlightClippedRatio > 0.03
        return SceneStats(
            category: isBacklit ? .backlit : category,
            meanLuminance: meanLum,
            highlightClippedRatio: hist.highlightClippedRatio,
            shadowClippedRatio: hist.shadowClippedRatio,
            dynamicRange: 0.72,
            saturationMean: 0.38,
            warmthBias: 0.0,
            hasFaces: hasFaces
        )
    }
}
