import CoreGraphics
import DarkLabCore
import Foundation
@preconcurrency import Vision

public enum HorizonStraightenDetector {
    public static func detectAngle(in cgImage: CGImage) -> Double? {
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        let request = VNDetectHorizonRequest()
        try? handler.perform([request])
        guard let obs = request.results?.first else { return nil }
        let deg = -Double(obs.angle) * 180.0 / .pi
        let clamped = min(max(deg, -25.0), 25.0)
        return StraightenMath.roundTenth(clamped)
    }
}
