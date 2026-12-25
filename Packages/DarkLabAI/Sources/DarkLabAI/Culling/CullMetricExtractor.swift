import CoreGraphics
import CoreImage
import DarkLabCore
import DarkLabRender
import Foundation
@preconcurrency import Vision

public enum CullMetricExtractor {
    public static func analyze(cgImage: CGImage) async -> PhotoQualityMetrics {
        let sharpness = computeLaplacianSharpness(cgImage)
        let (faceCount, eyesScore, smileScore) = detectFaceMetrics(cgImage)
        let exposureScore = computeExposureHealth(cgImage)
        let framingScore = detectFramingScore(cgImage)
        let featureVec = extractFeatureVector(cgImage)
        return PhotoQualityMetrics(
            sharpnessScore: sharpness,
            faceCount: faceCount,
            eyesOpenScore: eyesScore,
            smileScore: smileScore,
            exposureScore: exposureScore,
            framingScore: framingScore,
            featureVector: featureVec
        )
    }

    public static func computeLaplacianSharpness(_ cgImage: CGImage) -> Double {
        let ci = CIImage(cgImage: cgImage)
        let scale = min(1.0, 256.0 / max(ci.extent.width, ci.extent.height))
        let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let ext = small.extent.integral
        let w = Int(ext.width), h = Int(ext.height)
        guard w > 4, h > 4 else { return 0.5 }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(small, toBitmap: &bytes, rowBytes: w * 4, bounds: ext, format: .RGBA8, colorSpace: cs)
        var energy = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let c = lum(bytes, y * w + x)
                let lap = abs(4 * c - lum(bytes, (y - 1) * w + x) - lum(bytes, (y + 1) * w + x) - lum(bytes, y * w + x - 1) - lum(bytes, y * w + x + 1))
                energy += lap
            }
        }
        let meanLap = energy / Double((w - 2) * (h - 2))
        return min(max(meanLap / 0.12, 0), 1)
    }

    private static func lum(_ b: [UInt8], _ idx: Int) -> Double {
        (0.2126 * Double(b[idx * 4]) + 0.7152 * Double(b[idx * 4 + 1]) + 0.0722 * Double(b[idx * 4 + 2])) / 255.0
    }

    private static func detectFaceMetrics(_ cgImage: CGImage) -> (Int, Double, Double) {
        let req = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        let faces = req.results ?? []
        guard !faces.isEmpty else { return (0, 1.0, 0.5) }
        var minEyeRatio = 1.0
        for face in faces {
            if let left = face.landmarks?.leftEye?.normalizedPoints,
               let right = face.landmarks?.rightEye?.normalizedPoints {
                let lr = eyeAspectRatio(left)
                let rr = eyeAspectRatio(right)
                minEyeRatio = min(minEyeRatio, min(lr, rr))
            }
        }
        let eyesOpen = min(max((minEyeRatio - 0.10) / 0.18, 0), 1)
        return (faces.count, eyesOpen, 0.75)
    }

    private static func eyeAspectRatio(_ pts: [CGPoint]) -> Double {
        guard pts.count >= 4 else { return 0.28 }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let w = Double((xs.max() ?? 1) - (xs.min() ?? 0))
        let h = Double((ys.max() ?? 0.3) - (ys.min() ?? 0))
        return w > 0.0001 ? h / w : 0.28
    }

    private static func computeExposureHealth(_ cgImage: CGImage) -> Double {
        let hist = HistogramCalculator.compute(CIImage(cgImage: cgImage))
        let clipPenalty = (hist.shadowClippedRatio + hist.highlightClippedRatio) * 2.5
        return min(max(1.0 - clipPenalty, 0), 1)
    }

    private static func detectFramingScore(_ cgImage: CGImage) -> Double {
        let req = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let box = req.results?.first?.salientObjects?.first?.boundingBox else { return 0.65 }
        let margin = min(box.minX, box.minY, 1 - box.maxX, 1 - box.maxY)
        return margin > 0.04 ? 0.85 : 0.55
    }

    private static func extractFeatureVector(_ cgImage: CGImage) -> [Float] {
        let req = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let obs = req.results?.first else { return [] }
        let count = obs.data.count / MemoryLayout<Float>.stride
        return obs.data.withUnsafeBytes { raw in
            Array(raw.bindMemory(to: Float.self).prefix(min(count, 64)))
        }
    }
}
