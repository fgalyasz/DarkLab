import Foundation

public struct NormalizedBox: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public var minX: Double { x }
    public var minY: Double { y }
    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var centerX: Double { x + width * 0.5 }
    public var centerY: Double { y + height * 0.5 }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct CropAnchors: Codable, Equatable, Sendable {
    public var subjectBox: NormalizedBox?
    public var faceBoxes: [NormalizedBox]
    public var horizonAngleDegrees: Double

    public init(
        subjectBox: NormalizedBox? = nil,
        faceBoxes: [NormalizedBox] = [],
        horizonAngleDegrees: Double = 0
    ) {
        self.subjectBox = subjectBox
        self.faceBoxes = faceBoxes
        self.horizonAngleDegrees = horizonAngleDegrees
    }
}

public enum CompositionRule: String, Codable, Equatable, Sendable, CaseIterable {
    case highlightSubject = "Highlight Main Subject"
    case ruleOfThirds = "Rule of Thirds"
    case centerHero = "Center Hero"
    case portraitHeadroom = "Portrait Headroom"
    case horizonThirds = "Horizon Thirds"
}
