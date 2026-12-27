import CoreGraphics
import CoreImage
import DarkLabCore
import DarkLabRender
import Foundation
@preconcurrency import Vision

private struct ExposureMetrics {
    let score: Double
    let shadowClipped: Double
    let highlightClipped: Double
    let meanLuminance: Double
    let contrastScore: Double
}

public enum CullMetricExtractor {
    public static func analyze(cgImage: CGImage) async -> PhotoQualityMetrics {
        let bitmap = renderBitmap(cgImage)
        let sharpness = bitmap.map { computeLaplacianSharpness(bytes: $0.bytes, width: $0.width, height: $0.height) } ?? 0.5
        let signature = bitmap.map { computeSpatialSignature(bytes: $0.bytes, width: $0.width, height: $0.height) } ?? []
        let (faceCount, eyesScore, smileScore, faceQuality) = detectFaceMetrics(cgImage)
        let exp = computeExposureMetrics(cgImage)
        let framingScore = detectFramingScore(cgImage)
        let featureVec = extractFeatureVector(cgImage, fallback: signature)
        return PhotoQualityMetrics(
            sharpnessScore: sharpness, faceCount: faceCount, eyesOpenScore: eyesScore,
            smileScore: smileScore, exposureScore: exp.score, framingScore: framingScore,
            featureVector: featureVec, shadowClippedRatio: exp.shadowClipped,
            highlightClippedRatio: exp.highlightClipped, meanLuminance: exp.meanLuminance,
            contrastScore: exp.contrastScore, faceQualityScore: faceQuality, visualSignature: signature
        )
    }

    public static func computeLaplacianSharpness(_ cgImage: CGImage) -> Double {
        guard let bmp = renderBitmap(cgImage) else { return 0.5 }
        return computeLaplacianSharpness(bytes: bmp.bytes, width: bmp.width, height: bmp.height)
    }

    private static func renderBitmap(_ cgImage: CGImage) -> (bytes: [UInt8], width: Int, height: Int)? {
        let ci = CIImage(cgImage: cgImage)
        let scale = min(1.0, 256.0 / max(ci.extent.width, ci.extent.height))
        let small = ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let ext = small.extent.integral
        let w = Int(ext.width), h = Int(ext.height)
        guard w > 4, h > 4, let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        MetalKernelLibrary.shared.ciContext.render(small, toBitmap: &bytes, rowBytes: w * 4, bounds: ext, format: .RGBA8, colorSpace: cs)
        return (bytes, w, h)
    }

    private static func computeLaplacianSharpness(bytes: [UInt8], width w: Int, height h: Int) -> Double {
        var energy = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let c = lum(bytes, y * w + x)
                let lap = abs(4 * c - lum(bytes, (y - 1) * w + x) - lum(bytes, (y + 1) * w + x) - lum(bytes, y * w + x - 1) - lum(bytes, y * w + x + 1))
                energy += lap
            }
        }
        return min(max((energy / Double((w - 2) * (h - 2))) / 0.12, 0), 1)
    }

    private static func computeSpatialSignature(bytes: [UInt8], width w: Int, height h: Int) -> [Float] {
        var sig = [Float](repeating: 0, count: 64)
        for gy in 0..<4 {
            for gx in 0..<4 {
                let avg = cellAverage(bytes: bytes, width: w, height: h, gx: gx, gy: gy)
                let base = (gy * 4 + gx) * 4
                sig[base] = avg.0; sig[base + 1] = avg.1; sig[base + 2] = avg.2; sig[base + 3] = avg.3
            }
        }
        return l2Normalize(sig)
    }

    private static func cellAverage(bytes: [UInt8], width w: Int, height h: Int, gx: Int, gy: Int) -> (Float, Float, Float, Float) {
        let x0 = gx * w / 4, x1 = max((gx + 1) * w / 4, x0 + 1)
        let y0 = gy * h / 4, y1 = max((gy + 1) * h / 4, y0 + 1)
        var sr = 0.0, sg = 0.0, sb = 0.0, sl = 0.0, count = 0.0
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * w + x) * 4
                let r = Double(bytes[i]) / 255.0, g = Double(bytes[i + 1]) / 255.0, b = Double(bytes[i + 2]) / 255.0
                sr += r; sg += g; sb += b; sl += 0.2126 * r + 0.7152 * g + 0.0722 * b; count += 1
            }
        }
        return (Float(sr / count), Float(sg / count), Float(sb / count), Float(sl / count))
    }

    private static func lum(_ b: [UInt8], _ idx: Int) -> Double {
        (0.2126 * Double(b[idx * 4]) + 0.7152 * Double(b[idx * 4 + 1]) + 0.0722 * Double(b[idx * 4 + 2])) / 255.0
    }

    private static func detectFaceMetrics(_ cgImage: CGImage) -> (Int, Double, Double, Double) {
        let landmarksReq = VNDetectFaceLandmarksRequest()
        let qualityReq = VNDetectFaceCaptureQualityRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([landmarksReq, qualityReq])
        let faces = landmarksReq.results ?? []
        guard !faces.isEmpty else { return (0, 1.0, 0.5, 0.75) }
        let eyesOpen = minEyeOpenScore(in: faces)
        let quality = minFaceQuality(in: qualityReq.results ?? [])
        return (faces.count, eyesOpen, 0.75, quality)
    }

    private static func minEyeOpenScore(in faces: [VNFaceObservation]) -> Double {
        var minEyeRatio = 1.0
        for face in faces {
            if let left = face.landmarks?.leftEye?.normalizedPoints,
               let right = face.landmarks?.rightEye?.normalizedPoints {
                minEyeRatio = min(minEyeRatio, min(eyeAspectRatio(left), eyeAspectRatio(right)))
            }
        }
        return min(max((minEyeRatio - 0.10) / 0.18, 0), 1)
    }

    private static func minFaceQuality(in faces: [VNFaceObservation]) -> Double {
        let qualities = faces.compactMap { $0.faceCaptureQuality.map(Double.init) }
        return qualities.min() ?? 0.75
    }

    private static func eyeAspectRatio(_ pts: [CGPoint]) -> Double {
        guard pts.count >= 4 else { return 0.28 }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let w = Double((xs.max() ?? 1) - (xs.min() ?? 0))
        let h = Double((ys.max() ?? 0.3) - (ys.min() ?? 0))
        return w > 0.0001 ? h / w : 0.28
    }

    private static func computeExposureMetrics(_ cgImage: CGImage) -> ExposureMetrics {
        let hist = HistogramCalculator.compute(CIImage(cgImage: cgImage))
        let meanLum = (0.2126 * Double(hist.meanRed) + 0.7152 * Double(hist.meanGreen) + 0.0722 * Double(hist.meanBlue)) / 255.0
        let p05 = percentile(hist.luminance, target: 0.05)
        let p95 = percentile(hist.luminance, target: 0.95)
        let contrast = min(max((p95 - p05) / 0.70, 0), 1)
        let clipPenalty = (hist.shadowClippedRatio + hist.highlightClippedRatio) * 2.5
        let lumPenalty = max(0.0, 0.18 - meanLum) * 1.8 + max(0.0, meanLum - 0.85) * 1.8
        let score = min(max(1.0 - clipPenalty - lumPenalty, 0), 1)
        return ExposureMetrics(score: score, shadowClipped: hist.shadowClippedRatio, highlightClipped: hist.highlightClippedRatio, meanLuminance: meanLum, contrastScore: contrast)
    }

    private static func percentile(_ bins: [Int], target: Double) -> Double {
        let total = bins.reduce(0, +)
        guard total > 0 else { return target }
        let cutoff = Int((Double(total) * target).rounded())
        var running = 0
        for (idx, count) in bins.enumerated() {
            running += count
            if running >= cutoff { return Double(idx) / 255.0 }
        }
        return 1.0
    }

    private static func detectFramingScore(_ cgImage: CGImage) -> Double {
        let req = VNGenerateAttentionBasedSaliencyImageRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let box = req.results?.first?.salientObjects?.first?.boundingBox else { return 0.65 }
        let margin = min(box.minX, box.minY, 1 - box.maxX, 1 - box.maxY)
        return margin > 0.04 ? 0.85 : 0.55
    }

    private static func extractFeatureVector(_ cgImage: CGImage, fallback: [Float]) -> [Float] {
        let req = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        guard let obs = req.results?.first, let raw = readFeatureFloats(obs), !raw.isEmpty else {
            return fallback
        }
        return l2Normalize(averagePool(raw, bins: 128))
    }

    private static func readFeatureFloats(_ obs: VNFeaturePrintObservation) -> [Float]? {
        if obs.elementType == .float {
            let count = min(obs.elementCount, obs.data.count / MemoryLayout<Float>.stride)
            return obs.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(count)) }
        }
        if obs.elementType == .double {
            let count = min(obs.elementCount, obs.data.count / MemoryLayout<Double>.stride)
            return obs.data.withUnsafeBytes { $0.bindMemory(to: Double.self).prefix(count).map(Float.init) }
        }
        return nil
    }

    private static func averagePool(_ values: [Float], bins: Int) -> [Float] {
        guard values.count > bins else { return values }
        return (0..<bins).map { bin in
            let start = bin * values.count / bins
            let end = max((bin + 1) * values.count / bins, start + 1)
            let sum = values[start..<end].reduce(0, +)
            return sum / Float(end - start)
        }
    }

    private static func l2Normalize(_ values: [Float]) -> [Float] {
        let norm = sqrt(values.reduce(0) { $0 + $1 * $1 })
        guard norm > 0 else { return values }
        return values.map { $0 / norm }
    }
}
