import CoreGraphics
import DarkLabCore
@preconcurrency import Vision

public enum SceneClassifier {
    public static func classify(_ cgImage: CGImage) -> SceneCategory {
        let faceReq = VNDetectFaceRectanglesRequest()
        let classReq = VNClassifyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([faceReq, classReq])
        let faces = faceReq.results ?? []
        if faces.count >= 3 { return .group }
        if faces.count >= 1 { return .portrait }
        let topLabels = (classReq.results ?? []).prefix(5).map { $0.identifier.lowercased() }
        if topLabels.contains(where: { $0.contains("sunset") || $0.contains("sunrise") }) { return .goldenHour }
        if topLabels.contains(where: { $0.contains("landscape") || $0.contains("mountain") || $0.contains("outdoor") }) { return .landscape }
        if topLabels.contains(where: { $0.contains("food") || $0.contains("meal") }) { return .food }
        if topLabels.contains(where: { $0.contains("architecture") || $0.contains("building") }) { return .architecture }
        if topLabels.contains(where: { $0.contains("night") || $0.contains("indoor") }) { return .indoorLowLight }
        return .general
    }
}
