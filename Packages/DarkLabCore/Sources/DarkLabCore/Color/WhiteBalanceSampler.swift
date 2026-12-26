import Foundation

public enum WhiteBalanceSampler {
    public static func solveTempTint(
        r: Double,
        g: Double,
        b: Double,
        current: WhiteBalanceSettings
    ) -> WhiteBalanceSettings {
        let cr = clamp(r, 0, 1)
        let cg = clamp(g, 0, 1)
        let cb = clamp(b, 0, 1)
        guard max(cr, max(cg, cb)) > 0.02 else { return current }
        let rbSum = max(cr + cb, 0.05)
        let kelvinDelta = clamp(((cr - cb) / rbSum) * -2800.0, -2500.0, 2500.0)
        let tintDelta = clamp((((cr + cb) * 0.5) - cg) * 140.0, -50.0, 50.0)
        let nextTemp = clamp(current.temp + kelvinDelta, 3000.0, 8500.0)
        let nextTint = clamp(current.tint + tintDelta, -60.0, 60.0)
        return WhiteBalanceSettings(temp: nextTemp, tint: nextTint)
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
