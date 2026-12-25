import Foundation

public enum ToneMatchAnchor: String, Codable, Equatable, Sendable, CaseIterable {
    case skinTones = "Skin Tones"
    case globalTone = "Global Exposure & WB"
    case skyFoliage = "Sky & Foliage"
    case customRegion = "Custom Region"
}

public struct OKLabStats: Codable, Equatable, Sendable {
    public var meanL: Double
    public var meanA: Double
    public var meanB: Double
    public var spreadL: Double
    public var sampleCount: Int

    public init(
        meanL: Double,
        meanA: Double,
        meanB: Double,
        spreadL: Double = 0.15,
        sampleCount: Int = 100
    ) {
        self.meanL = meanL
        self.meanA = meanA
        self.meanB = meanB
        self.spreadL = spreadL
        self.sampleCount = sampleCount
    }

    public func distance(to other: OKLabStats) -> Double {
        let dl = meanL - other.meanL
        let da = meanA - other.meanA
        let db = meanB - other.meanB
        return sqrt(dl * dl + da * da + db * db)
    }
}

public enum OKLabMath {
    public static func linearSRGBToOKLab(r: Double, g: Double, b: Double) -> (Double, Double, Double) {
        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
        let l3 = cbrt(max(l, 0))
        let m3 = cbrt(max(m, 0))
        let s3 = cbrt(max(s, 0))
        let L = 0.2104542553 * l3 + 0.7936177850 * m3 - 0.0040720468 * s3
        let a = 1.9779984951 * l3 - 2.4285922050 * m3 + 0.4505937099 * s3
        let bVal = 0.0259040371 * l3 + 0.7827717662 * m3 - 0.8086757660 * s3
        return (L, a, bVal)
    }
}
