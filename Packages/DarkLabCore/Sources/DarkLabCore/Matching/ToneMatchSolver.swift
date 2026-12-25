import Foundation

public enum ToneMatchWarning: String, Equatable, Sendable {
    case none
    case mixedLighting
    case missingTargetSamples
}

public struct ToneMatchOutcome: Equatable, Sendable {
    public let recipe: EditRecipe
    public let deltaE: Double
    public let warning: ToneMatchWarning

    public init(recipe: EditRecipe, deltaE: Double, warning: ToneMatchWarning) {
        self.recipe = recipe
        self.deltaE = deltaE
        self.warning = warning
    }
}

public enum ToneMatchSolver {
    public static func solve(
        reference: OKLabStats,
        target: OKLabStats,
        baseRecipe: EditRecipe = .identity,
        anchor: ToneMatchAnchor = .skinTones,
        strength: Double = 1.0
    ) -> ToneMatchOutcome {
        guard reference.sampleCount > 0, target.sampleCount > 0 else {
            return ToneMatchOutcome(recipe: baseRecipe, deltaE: 0, warning: .missingTargetSamples)
        }
        let deltaE = reference.distance(to: target)
        let warning: ToneMatchWarning = deltaE > 0.25 ? .mixedLighting : .none
        let solved = computeAdjustedRecipe(ref: reference, tgt: target, base: baseRecipe, anchor: anchor)
        let blended = RecipeSync.blend(from: baseRecipe, to: solved, amount: min(max(strength, 0), 1))
        return ToneMatchOutcome(recipe: blended, deltaE: deltaE, warning: warning)
    }

    private static func computeAdjustedRecipe(
        ref: OKLabStats,
        tgt: OKLabStats,
        base: EditRecipe,
        anchor: ToneMatchAnchor
    ) -> EditRecipe {
        var out = base
        let dl = ref.meanL - tgt.meanL
        let da = ref.meanA - tgt.meanA
        let db = ref.meanB - tgt.meanB
        out.tone.exposure = clamp(base.tone.exposure + dl * 2.4, -2.5, 2.5)
        out.wb.temp = clamp(base.wb.temp + db * 4200, 3000, 8000)
        out.wb.tint = clamp(base.wb.tint + da * 220, -60, 60)
        if anchor == .skinTones {
            out.hsl.orange.hue = clamp(base.hsl.orange.hue + da * 40, -25, 25)
            out.hsl.orange.luminance = clamp(base.hsl.orange.luminance + dl * 0.4, -0.3, 0.3)
        }
        return out
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
