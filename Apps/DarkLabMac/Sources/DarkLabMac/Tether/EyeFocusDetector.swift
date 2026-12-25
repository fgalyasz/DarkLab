import CoreGraphics
import DarkLabTether
import Vision

public enum EyeFocusDetector {
    public static func detectEyes(in cgImage: CGImage) -> [DarkLabTether.NormalizedPoint] {
        let request = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
        guard let faces = request.results, !faces.isEmpty else { return [] }
        var points: [DarkLabTether.NormalizedPoint] = []
        for face in faces.prefix(3) {
            if let left = eyeCenter(face.landmarks?.leftEye, in: face.boundingBox) {
                points.append(left)
            }
            if let right = eyeCenter(face.landmarks?.rightEye, in: face.boundingBox) {
                points.append(right)
            }
        }
        return points
    }

    private static func eyeCenter(_ region: VNFaceLandmarkRegion2D?, in faceBox: CGRect) -> DarkLabTether.NormalizedPoint? {
        guard let region, region.pointCount > 0 else { return nil }
        let pts = region.normalizedPoints
        let avgX = pts.reduce(0.0) { $0 + Double($1.x) } / Double(pts.count)
        let avgY = pts.reduce(0.0) { $0 + Double($1.y) } / Double(pts.count)
        let x = faceBox.minX + avgX * faceBox.width
        let yTopDown = 1.0 - (faceBox.minY + avgY * faceBox.height)
        return DarkLabTether.NormalizedPoint(x: x, y: yTopDown)
    }
}
