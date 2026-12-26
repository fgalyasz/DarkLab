import Foundation

public enum ColorWheelMath {
    public static func hueSaturation(dx: Double, dy: Double, maxRadius: Double) -> (hue: Double, saturation: Double) {
        let safeRadius = max(maxRadius, 1.0)
        let sat = min(hypot(dx, dy) / safeRadius, 1.0)
        var deg = atan2(dy, dx) * 180.0 / .pi
        if deg < 0 { deg += 360.0 }
        return (deg, sat)
    }

    public static func puckOffset(hue: Double, saturation: Double, maxRadius: Double) -> (dx: Double, dy: Double) {
        let rad = hue * .pi / 180.0
        let dist = min(max(saturation, 0), 1) * max(maxRadius, 1.0)
        return (cos(rad) * dist, sin(rad) * dist)
    }
}
