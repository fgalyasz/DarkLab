import CoreGraphics
import DarkLabCore
import Foundation
@preconcurrency import Vision

public enum CropAnchorDetector {
    public static func detect(in cgImage: CGImage) -> CropAnchors {
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        let faceReq = VNDetectFaceRectanglesRequest()
        let salReq = VNGenerateAttentionBasedSaliencyImageRequest()
        let horReq = VNDetectHorizonRequest()
        try? handler.perform([faceReq, salReq, horReq])
        let faces = (faceReq.results ?? []).map { flipVisionBox($0.boundingBox) }
        let subject = salReq.results?.first?.salientObjects?.first.map { flipVisionBox($0.boundingBox) }
        let angle = (horReq.results?.first?.angle ?? 0) * 180.0 / .pi
        return CropAnchors(subjectBox: subject, faceBoxes: faces, horizonAngleDegrees: Double(angle))
    }

    private static func flipVisionBox(_ b: CGRect) -> NormalizedBox {
        NormalizedBox(x: b.minX, y: 1.0 - b.maxY, width: b.width, height: b.height)
    }
}
