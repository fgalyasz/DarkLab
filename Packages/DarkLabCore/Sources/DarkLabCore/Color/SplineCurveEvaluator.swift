import Foundation

public enum SplineCurveEvaluator {
    public static func evaluateLUT(points: [CurvePoint], samples: Int = 256) -> [Double] {
        let count = max(samples, 2)
        let sorted = normalizedPoints(points)
        let tangents = fritschCarlsonTangents(sorted)
        return (0..<count).map { idx in
            let x = Double(idx) / Double(count - 1)
            return clamp(evaluateSegment(x: x, points: sorted, tangents: tangents), 0, 1)
        }
    }

    public static func evaluate(x: Double, points: [CurvePoint]) -> Double {
        let sorted = normalizedPoints(points)
        let tangents = fritschCarlsonTangents(sorted)
        return clamp(evaluateSegment(x: clamp(x, 0, 1), points: sorted, tangents: tangents), 0, 1)
    }

    public static func upsertPoint(
        _ point: CurvePoint,
        in points: [CurvePoint],
        threshold: Double = 0.04
    ) -> [CurvePoint] {
        var pts = normalizedPoints(points)
        let clamped = CurvePoint(x: clamp(point.x, 0, 1), y: clamp(point.y, 0, 1))
        if let idx = pts.firstIndex(where: { abs($0.x - clamped.x) <= threshold }) {
            let fixedX = idx == 0 ? 0.0 : (idx == pts.count - 1 ? 1.0 : clamped.x)
            pts[idx] = CurvePoint(x: fixedX, y: clamped.y)
        } else {
            pts.append(clamped)
            pts.sort { $0.x < $1.x }
        }
        return pts
    }

    public static func removePoint(at index: Int, from points: [CurvePoint]) -> [CurvePoint] {
        let pts = normalizedPoints(points)
        guard pts.indices.contains(index), index > 0, index < pts.count - 1 else { return pts }
        var copy = pts
        copy.remove(at: index)
        return copy
    }

    private static func normalizedPoints(_ points: [CurvePoint]) -> [CurvePoint] {
        let valid = points
            .map { CurvePoint(x: clamp($0.x, 0, 1), y: clamp($0.y, 0, 1)) }
            .sorted { $0.x < $1.x }
        guard valid.count >= 2 else { return ToneCurveSettings.linearPoints }
        return valid
    }

    private static func fritschCarlsonTangents(_ pts: [CurvePoint]) -> [Double] {
        let n = pts.count
        var deltas = [Double](repeating: 0, count: max(n - 1, 1))
        for i in 0..<(n - 1) {
            let dx = max(pts[i + 1].x - pts[i].x, 1e-5)
            deltas[i] = (pts[i + 1].y - pts[i].y) / dx
        }
        var m = initialTangents(n: n, deltas: deltas)
        enforceMonotonicity(&m, deltas: deltas)
        return m
    }

    private static func initialTangents(n: Int, deltas: [Double]) -> [Double] {
        var m = [Double](repeating: 0, count: n)
        m[0] = deltas[0]
        m[n - 1] = deltas[deltas.count - 1]
        for i in 1..<(n - 1) {
            if deltas[i - 1] * deltas[i] <= 0 {
                m[i] = 0
            } else {
                m[i] = (deltas[i - 1] + deltas[i]) * 0.5
            }
        }
        return m
    }

    private static func enforceMonotonicity(_ m: inout [Double], deltas: [Double]) {
        for i in 0..<deltas.count {
            let d = deltas[i]
            if abs(d) < 1e-8 {
                m[i] = 0; m[i + 1] = 0
                continue
            }
            let a = m[i] / d
            let b = m[i + 1] / d
            let sq = a * a + b * b
            if sq > 9.0 {
                let t = 3.0 / sqrt(sq)
                m[i] = t * a * d
                m[i + 1] = t * b * d
            }
        }
    }

    private static func evaluateSegment(x: Double, points: [CurvePoint], tangents: [Double]) -> Double {
        if x <= points[0].x { return points[0].y }
        if x >= points[points.count - 1].x { return points[points.count - 1].y }
        let idx = max(0, min(points.count - 2, (points.lastIndex(where: { $0.x <= x }) ?? 0)))
        let p0 = points[idx], p1 = points[idx + 1]
        let h = max(p1.x - p0.x, 1e-5)
        let t = (x - p0.x) / h
        let t2 = t * t, t3 = t2 * t
        let h00 = 2 * t3 - 3 * t2 + 1
        let h10 = t3 - 2 * t2 + t
        let h01 = -2 * t3 + 3 * t2
        let h11 = t3 - t2
        return h00 * p0.y + h10 * h * tangents[idx] + h01 * p1.y + h11 * h * tangents[idx + 1]
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
