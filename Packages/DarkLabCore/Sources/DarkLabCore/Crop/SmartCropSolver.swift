import Foundation

public enum SmartCropSolver {
    public static func solve(
        anchors: CropAnchors,
        imageAspect: Double,
        targetAspect: Double,
        rule: CompositionRule = .highlightSubject,
        levelHorizon: Bool = true,
        preserving baseGeometry: GeometrySettings = GeometrySettings()
    ) -> GeometrySettings {
        let angle = levelHorizon
            ? clamp(baseGeometry.straightenAngle + anchors.horizonAngleDegrees, -15, 15)
            : baseGeometry.straightenAngle
        let safeBounds = inscribedBounds(angleDegrees: angle)
        let normTarget = targetAspect / max(imageAspect, 0.01)
        let facesUnion = unionBox(anchors.faceBoxes)
        let focus = facesUnion ?? anchors.subjectBox ?? NormalizedBox(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let (w, h) = fittedDimensions(bounds: safeBounds, normalizedAspect: normTarget, required: facesUnion)
        let origin = placedOrigin(bounds: safeBounds, size: (w, h), focus: focus, faces: facesUnion, rule: rule)
        var out = baseGeometry
        out.cropRect = CropRect(x: origin.0, y: origin.1, width: w, height: h)
        out.straightenAngle = angle
        out.aspectRatioPreset = presetFor(targetAspect)
        return out
    }

    public static func inscribedBounds(angleDegrees: Double) -> NormalizedBox {
        let rad = abs(angleDegrees) * .pi / 180.0
        guard rad > 0.0001 else { return NormalizedBox(x: 0, y: 0, width: 1, height: 1) }
        let scale = 1.0 / (cos(rad) + sin(rad))
        let pad = (1.0 - scale) * 0.5
        return NormalizedBox(x: pad, y: pad, width: scale, height: scale)
    }

    private static func fittedDimensions(
        bounds: NormalizedBox,
        normalizedAspect: Double,
        required: NormalizedBox?
    ) -> (Double, Double) {
        var w = bounds.width
        var h = w / max(normalizedAspect, 0.01)
        if h > bounds.height {
            h = bounds.height
            w = h * normalizedAspect
        }
        if let req = required {
            let scaleUp = max(req.width * 1.15 / max(w, 0.001), req.height * 1.25 / max(h, 0.001))
            if scaleUp > 1.0 {
                let clamped = min(scaleUp, min(bounds.width / w, bounds.height / h))
                w *= clamped
                h *= clamped
            }
        }
        return (w, h)
    }

    private static func placedOrigin(
        bounds: NormalizedBox,
        size: (Double, Double),
        focus: NormalizedBox,
        faces: NormalizedBox?,
        rule: CompositionRule
    ) -> (Double, Double) {
        let (w, h) = size
        let targetAnchorY = rule == .portraitHeadroom ? 0.33 : (rule == .ruleOfThirds ? 0.38 : 0.50)
        var x = focus.centerX - w * 0.5
        var y = focus.centerY - h * targetAnchorY
        if let f = faces {
            let padX = min(0.03, w * 0.08)
            let padY = min(0.04, h * 0.10)
            x = clamp(x, f.maxX + padX - w, f.minX - padX)
            y = clamp(y, f.maxY + padY - h, f.minY - padY)
        }
        x = clamp(x, bounds.minX, bounds.maxX - w)
        y = clamp(y, bounds.minY, bounds.maxY - h)
        return (x, y)
    }

    private static func unionBox(_ boxes: [NormalizedBox]) -> NormalizedBox? {
        guard let first = boxes.first else { return nil }
        var minX = first.minX, minY = first.minY, maxX = first.maxX, maxY = first.maxY
        for b in boxes.dropFirst() {
            minX = min(minX, b.minX); minY = min(minY, b.minY)
            maxX = max(maxX, b.maxX); maxY = max(maxY, b.maxY)
        }
        return NormalizedBox(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func presetFor(_ ratio: Double) -> AspectRatioPreset {
        if abs(ratio - 0.8) < 0.02 { return .ratio4x5 }
        if abs(ratio - 1.5) < 0.02 { return .ratio3x2 }
        if abs(ratio - 1.0) < 0.02 { return .ratio1x1 }
        if abs(ratio - 16.0 / 9.0) < 0.02 { return .ratio16x9 }
        if abs(ratio - 1.25) < 0.02 { return .ratio5x4 }
        return .custom
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        let lower = min(lo, hi)
        let upper = max(lo, hi)
        return min(max(v, lower), upper)
    }
}
