import CoreGraphics
import Foundation

public enum DevelopFilmstripMath {
    public static let minHeight: Double = 56
    public static let maxHeight: Double = 240
    public static let defaultHeight: Double = 82

    public static func clampHeight(_ height: Double) -> Double {
        min(max(height, minHeight), maxHeight)
    }

    public static func thumbnailSize(forPanelHeight height: Double) -> CGSize {
        let clamped = clampHeight(height)
        let thumbH = max(clamped - 18, 36)
        let thumbW = (thumbH * 4.0 / 3.0).rounded()
        return CGSize(width: thumbW, height: thumbH)
    }
}

public enum LibraryGridLayoutMath {
    public static let minColumns = 2
    public static let maxColumns = 12
    public static let highResLogicalWidthThreshold: Double = 2560

    public static func defaultColumnsPerRow(screenLogicalWidth: Double) -> Int {
        screenLogicalWidth >= highResLogicalWidthThreshold ? 10 : 5
    }

    public static func clampColumns(_ columns: Int) -> Int {
        min(max(columns, minColumns), maxColumns)
    }

    public static func sliderValue(forColumns columns: Int) -> Double {
        Double(minColumns + maxColumns - clampColumns(columns))
    }

    public static func columns(forSliderValue value: Double) -> Int {
        clampColumns(minColumns + maxColumns - Int(value.rounded()))
    }

    public static func thumbnailHeight(
        containerWidth: Double,
        columns: Int,
        padding: Double = 16,
        spacing: Double = 12
    ) -> Double {
        let cols = clampColumns(columns)
        let totalSpacing = padding * 2 + spacing * Double(cols - 1)
        let cardWidth = max((containerWidth - totalSpacing) / Double(cols), 64)
        return max((cardWidth - 16) * 0.75, 48)
    }
}
