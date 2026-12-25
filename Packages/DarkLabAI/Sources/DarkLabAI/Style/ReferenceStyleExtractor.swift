import CoreGraphics
import DarkLabCore
import Foundation

public enum ReferenceStyleExtractor {
    public static func extract(from cgImage: CGImage, name: String = "Matched Reference Look") -> StyleSignature {
        let global = SemanticTargetSampler.sample(cgImage: cgImage, anchor: .globalTone)
        let warmth = min(max(global.meanB * 3800, -600), 600)
        let contrast = min(max((global.spreadL - 0.35) * 0.8, -0.2), 0.3)
        let hue = atan2(global.meanB, global.meanA) * 180.0 / .pi
        let normalizedHue = hue < 0 ? hue + 360.0 : hue
        let chroma = min(sqrt(global.meanA * global.meanA + global.meanB * global.meanB) * 2.5, 0.30)
        return StyleSignature(
            id: "ref-\(UUID().uuidString.prefix(8))",
            name: name,
            contrast: contrast,
            matteBlackLift: global.meanL > 0.45 ? 0.05 : 0.02,
            highlightsFade: -0.04,
            vibrance: 0.10,
            saturation: -0.04,
            warmth: warmth,
            shadowsWheel: ColorWheel(hue: normalizedHue, saturation: chroma * 0.6, luminance: 0),
            highlightsWheel: ColorWheel(hue: 42, saturation: chroma * 0.7, luminance: 0),
            filmGrain: FilmGrainPreset.portra400Fine.settings
        )
    }
}
