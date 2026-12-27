import CoreGraphics
import Foundation

public struct SampledRGB: Equatable, Sendable {
    public let red: Int
    public let green: Int
    public let blue: Int

    public init(red: Int, green: Int, blue: Int) {
        self.red = min(max(red, 0), 255)
        self.green = min(max(green, 0), 255)
        self.blue = min(max(blue, 0), 255)
    }

    public static func fromUnit(r: Double, g: Double, b: Double) -> SampledRGB {
        SampledRGB(
            red: Int((r * 255.0).rounded()),
            green: Int((g * 255.0).rounded()),
            blue: Int((b * 255.0).rounded())
        )
    }

    public var tuple: (Int, Int, Int) { (red, green, blue) }
}

public struct FloatingWindowOrigin: Equatable, Sendable, Codable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public enum FloatingHistogramWindowMath {
    public static let panelSize = CGSize(width: 220, height: 106)
    public static let defaultInset: CGFloat = 14

    public static func defaultOrigin(
        inCanvasScreenFrame canvasFrame: CGRect,
        panelSize: CGSize = panelSize,
        inset: CGFloat = defaultInset
    ) -> CGPoint {
        CGPoint(
            x: canvasFrame.minX + inset,
            y: canvasFrame.maxY - inset - panelSize.height
        )
    }

    public static func clampedOrigin(
        _ origin: CGPoint,
        panelSize: CGSize = panelSize,
        visibleScreenFrames: [CGRect]
    ) -> CGPoint {
        guard !visibleScreenFrames.isEmpty else { return origin }
        let target = targetScreen(for: origin, panelSize: panelSize, screens: visibleScreenFrames)
        let maxX = max(target.minX, target.maxX - panelSize.width)
        let maxY = max(target.minY, target.maxY - panelSize.height)
        return CGPoint(
            x: min(max(origin.x, target.minX), maxX),
            y: min(max(origin.y, target.minY), maxY)
        )
    }

    public static func resolvedOrigin(
        savedOrigin: FloatingWindowOrigin?,
        canvasScreenFrame: CGRect,
        panelSize: CGSize = panelSize,
        visibleScreenFrames: [CGRect]
    ) -> CGPoint {
        let candidate = savedOrigin?.cgPoint ?? defaultOrigin(
            inCanvasScreenFrame: canvasScreenFrame,
            panelSize: panelSize
        )
        return clampedOrigin(candidate, panelSize: panelSize, visibleScreenFrames: visibleScreenFrames)
    }

    private static func targetScreen(for origin: CGPoint, panelSize: CGSize, screens: [CGRect]) -> CGRect {
        let center = CGPoint(x: origin.x + panelSize.width * 0.5, y: origin.y + panelSize.height * 0.5)
        if let containing = screens.first(where: { $0.contains(center) }) {
            return containing
        }
        return screens.min(by: { distanceSquared(center, to: $0) < distanceSquared(center, to: $1) }) ?? screens[0]
    }

    private static func distanceSquared(_ point: CGPoint, to rect: CGRect) -> CGFloat {
        let cx = min(max(point.x, rect.minX), rect.maxX)
        let cy = min(max(point.y, rect.minY), rect.maxY)
        let dx = point.x - cx
        let dy = point.y - cy
        return dx * dx + dy * dy
    }
}
