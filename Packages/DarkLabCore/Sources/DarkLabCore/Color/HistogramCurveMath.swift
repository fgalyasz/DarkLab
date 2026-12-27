import Foundation

public struct NormalizedRGBCurves: Equatable, Sendable {
    public let red: [Double]
    public let green: [Double]
    public let blue: [Double]
    public let overlap: [Double]

    public init(red: [Double], green: [Double], blue: [Double], overlap: [Double]) {
        self.red = red
        self.green = green
        self.blue = blue
        self.overlap = overlap
    }
}

public enum HistogramCurveMath {
    public static func normalize(red: [Int], green: [Int], blue: [Int]) -> NormalizedRGBCurves {
        let count = min(red.count, min(green.count, blue.count))
        guard count > 0 else {
            return NormalizedRGBCurves(red: [], green: [], blue: [], overlap: [])
        }
        let peak = Double(sharedPeak(red: red, green: green, blue: blue, count: count))
        let r = smoothCurve(normalizedChannel(red, count: count, peak: peak))
        let g = smoothCurve(normalizedChannel(green, count: count, peak: peak))
        let b = smoothCurve(normalizedChannel(blue, count: count, peak: peak))
        let overlap = (0..<count).map { min(r[$0], min(g[$0], b[$0])) }
        return NormalizedRGBCurves(red: r, green: g, blue: b, overlap: overlap)
    }

    private static func sharedPeak(red: [Int], green: [Int], blue: [Int], count: Int) -> Int {
        let interiorPeak = count > 4
            ? max(maxRange(red, 2..<(count - 2)), maxRange(green, 2..<(count - 2)), maxRange(blue, 2..<(count - 2)))
            : 0
        if interiorPeak > 0 { return interiorPeak }
        return max(1, maxRange(red, 0..<count), maxRange(green, 0..<count), maxRange(blue, 0..<count))
    }

    private static func maxRange(_ bins: [Int], _ range: Range<Int>) -> Int {
        bins[range].max() ?? 0
    }

    private static func normalizedChannel(_ bins: [Int], count: Int, peak: Double) -> [Double] {
        (0..<count).map { min(max(Double(bins[$0]) / peak, 0.0), 1.0) }
    }

    private static func smoothCurve(_ values: [Double]) -> [Double] {
        guard values.count > 2 else { return values }
        return values.indices.map { idx in
            let prev = idx > 0 ? values[idx - 1] : values[idx]
            let next = idx + 1 < values.count ? values[idx + 1] : values[idx]
            return 0.2 * prev + 0.6 * values[idx] + 0.2 * next
        }
    }
}
