import CoreGraphics
import Foundation

public enum StraightenMath {
    public static let angleRange: ClosedRange<Double> = -45.0...45.0

    public static func clampAngle(_ degrees: Double) -> Double {
        min(max(degrees, angleRange.lowerBound), angleRange.upperBound)
    }

    public static func clampPoint(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, rect.minX), rect.maxX),
            y: min(max(point.y, rect.minY), rect.maxY)
        )
    }

    public static func roundTenth(_ degrees: Double) -> Double {
        (degrees * 10.0).rounded() / 10.0
    }

    public static func referenceLineDeltaDegrees(
        from start: CGPoint,
        to end: CGPoint,
        minimumLength: CGFloat = 12
    ) -> Double? {
        let dx = Double(end.x - start.x)
        let dy = Double(end.y - start.y)
        guard hypot(dx, dy) >= Double(minimumLength) else { return nil }
        return abs(dx) >= abs(dy) ? horizontalDelta(dx: dx, dy: dy) : verticalDelta(dx: dx, dy: dy)
    }

    public static func combinedAngle(current: Double, delta: Double) -> Double {
        roundTenth(clampAngle(current + delta))
    }

    public static func inscribedScale(angleDegrees: Double, aspect: Double) -> Double {
        let rad = abs(angleDegrees) * .pi / 180.0
        guard rad > 0.0001 else { return 1.0 }
        let safeAspect = max(aspect, 0.1)
        return max(abs(cos(rad)) + abs(sin(rad)) * safeAspect, abs(cos(rad)) + abs(sin(rad)) / safeAspect)
    }

    private static func horizontalDelta(dx: Double, dy: Double) -> Double {
        let nx = dx < 0 ? -dx : dx
        let ny = dx < 0 ? -dy : dy
        return -atan2(ny, nx) * 180.0 / .pi
    }

    private static func verticalDelta(dx: Double, dy: Double) -> Double {
        let nx = dy < 0 ? -dx : dx
        let ny = dy < 0 ? -dy : dy
        return atan2(nx, ny) * 180.0 / .pi
    }
}
