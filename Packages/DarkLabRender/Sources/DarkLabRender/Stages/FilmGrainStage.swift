import CoreImage
import DarkLabCore
import Foundation
import Metal

public enum FilmGrainStage {
    public static func apply(_ image: CIImage, settings: FilmGrainSettings) -> CIImage {
        guard settings.amount > 0.001,
              image.extent.width > 0,
              image.extent.height > 0 else { return image }
        let args: [String: Any] = ["settings": settings]
        return (try? FilmGrainProcessorKernel.apply(
            withExtent: image.extent,
            inputs: [image],
            arguments: args
        )) ?? image
    }
}

private struct MetalFilmGrainParams {
    var amount: Float
    var size: Float
    var roughness: Float
    var shadowWeight: Float
    var midtoneWeight: Float
    var highlightWeight: Float
    var chromaticity: Float
    var seed: UInt32
}

private final class FilmGrainProcessorKernel: CIImageProcessorKernel {
    override class var outputFormat: CIFormat { .RGBAh }

    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }

    override class func roi(
        forInput input: Int32,
        arguments: [String: Any]?,
        outputRect: CGRect
    ) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: CIImageProcessorOutput
    ) throws {
        guard let input = inputs?.first,
              let settings = arguments?["settings"] as? FilmGrainSettings else { return }
        if let cb = output.metalCommandBuffer,
           let inTex = input.metalTexture,
           let outTex = output.metalTexture,
           let pipeline = MetalKernelLibrary.shared.pipeline(named: "filmGrainKernel"),
           let enc = cb.makeComputeCommandEncoder() {
            var params = MetalFilmGrainParams(
                amount: Float(settings.amount),
                size: Float(settings.size),
                roughness: Float(settings.roughness),
                shadowWeight: Float(settings.shadowWeight),
                midtoneWeight: Float(settings.midtoneWeight),
                highlightWeight: Float(settings.highlightWeight),
                chromaticity: Float(settings.chromaticity),
                seed: settings.seed
            )
            enc.setComputePipelineState(pipeline)
            enc.setTexture(inTex, index: 0)
            enc.setTexture(outTex, index: 1)
            withUnsafeBytes(of: &params) { raw in
                if let base = raw.baseAddress { enc.setBytes(base, length: raw.count, index: 0) }
            }
            let w = outTex.width, h = outTex.height
            let tg = MTLSize(width: 16, height: 16, depth: 1)
            let grid = MTLSize(width: (w + 15) / 16 * 16, height: (h + 15) / 16 * 16, depth: 1)
            enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
            enc.endEncoding()
            return
        }
        processCPUFallback(input: input, output: output, settings: settings)
    }

    private static func processCPUFallback(
        input: CIImageProcessorInput,
        output: CIImageProcessorOutput,
        settings: FilmGrainSettings
    ) {
        let w = Int(output.region.width), h = Int(output.region.height)
        let inPtr = input.baseAddress.assumingMemoryBound(to: Float16.self)
        let outPtr = output.baseAddress.assumingMemoryBound(to: Float16.self)
        let inStride = input.bytesPerRow / MemoryLayout<Float16>.size
        let outStride = output.bytesPerRow / MemoryLayout<Float16>.size
        let period = grainPeriod(width: w, height: h, size: settings.size)
        for y in 0..<h {
            for x in 0..<w {
                applyGrainToPixel(x: x, y: y, period: period, inPtr: inPtr, outPtr: outPtr, inStride: inStride, outStride: outStride, settings: settings)
            }
        }
    }

    private static func grainPeriod(width: Int, height: Int, size: Double) -> Double {
        let resScale = Double(max(min(width, height), 512)) / 1440.0
        let t = min(max(size, 0), 1)
        return max((1.15 + (4.6 - 1.15) * t) * resScale, 0.65)
    }

    private static func monoGrainSample(u: Double, v: Double, seed: UInt32, roughness: Double) -> Double {
        let rgh = min(max(roughness, 0), 1)
        let n1 = quintic(u * 1.28, v * 1.28, seed)
        let n2 = quintic((u * 0.7986 - v * 0.6018) * 0.78, (u * 0.6018 + v * 0.7986) * 0.78, seed ^ 0x9E3779B9)
        let n3 = quintic((u * 0.2924 - v * 0.9563) * 0.40, (u * 0.9563 + v * 0.2924) * 0.40, seed ^ 0x517CC1B7)
        let nClump = quintic((u * -0.3907 - v * 0.9205) * 0.30, (u * 0.9205 + v * -0.3907) * 0.30, seed ^ 0x27D4EB2D)
        let w1 = 0.68 + (0.46 - 0.68) * rgh
        let w3 = 0.22 + (0.48 - 0.22) * rgh
        let clump = 1.0 + (0.60 + 1.35 * (nClump + 0.5) - 1.0) * rgh
        return (n1 * w1 + n2 * 0.44 + n3 * w3) * clump * 1.25
    }

    private static func dyeChromaSample(u: Double, v: Double, seed: UInt32) -> (Double, Double, Double) {
        let du = (u * 0.8660 - v * 0.5000) * 0.72
        let dv = (u * 0.5000 + v * 0.8660) * 0.72
        let dr = quintic(du, dv, seed &+ 11)
        let dg = quintic(du, dv, seed &+ 23)
        let db = quintic(du, dv, seed &+ 37)
        let lum = 0.2126 * dr + 0.7152 * dg + 0.0722 * db
        return ((dr - lum) * 1.35, (dg - lum) * 1.35, (db - lum) * 1.35)
    }

    private static func applyGrainToPixel(
        x: Int, y: Int, period: Double,
        inPtr: UnsafePointer<Float16>, outPtr: UnsafeMutablePointer<Float16>,
        inStride: Int, outStride: Int, settings: FilmGrainSettings
    ) {
        let iIdx = y * inStride + x * 4, oIdx = y * outStride + x * 4
        let r = Double(inPtr[iIdx]), g = Double(inPtr[iIdx + 1]), b = Double(inPtr[iIdx + 2])
        if max(r, max(g, b)) >= 1.001 {
            outPtr[oIdx] = Float16(max(r, 0)); outPtr[oIdx + 1] = Float16(max(g, 0))
            outPtr[oIdx + 2] = Float16(max(b, 0)); outPtr[oIdx + 3] = inPtr[iIdx + 3]
            return
        }
        writeGrainedPixel(x: x, y: y, period: period, rgb: (r, g, b), alpha: inPtr[iIdx + 3], outPtr: outPtr, oIdx: oIdx, settings: settings)
    }

    private static func writeGrainedPixel(
        x: Int, y: Int, period: Double, rgb: (Double, Double, Double),
        alpha: Float16, outPtr: UnsafeMutablePointer<Float16>, oIdx: Int, settings: FilmGrainSettings
    ) {
        let u = (Double(x) + Double(settings.seed % 997) * 13.7) / period
        let v = (Double(y) + Double((settings.seed / 997) % 997) * 17.3) / period
        let mono = monoGrainSample(u: u, v: v, seed: settings.seed, roughness: settings.roughness)
        let dye = dyeChromaSample(u: u, v: v, seed: settings.seed)
        let chroma = min(max(settings.chromaticity, 0), 1)
        let sr = linToSRGB(rgb.0), sg = linToSRGB(rgb.1), sb = linToSRGB(rgb.2)
        let lum = min(max(0.2126 * sr + 0.7152 * sg + 0.0722 * sb, 0), 1)
        let str = min(max(settings.amount, 0), 1) * (0.40 + 0.16 * min(max(settings.roughness, 0), 1)) * grainEnv(lum: lum, s: settings)
        outPtr[oIdx] = Float16(srgbToLin(min(max(sr + (mono + dye.0 * chroma) * str, 0), 1)))
        outPtr[oIdx + 1] = Float16(srgbToLin(min(max(sg + (mono + dye.1 * chroma) * str, 0), 1)))
        outPtr[oIdx + 2] = Float16(srgbToLin(min(max(sb + (mono + dye.2 * chroma) * str, 0), 1)))
        outPtr[oIdx + 3] = alpha
    }

    private static func grainEnv(lum: Double, s: FilmGrainSettings) -> Double {
        let shad = max(0, 1.0 - lum * 2.5)
        let high = max(0, (lum - 0.6) * 2.5)
        let mid = max(0, 1.0 - shad - high)
        let roll = smoothstep(0, 0.06, lum) * (1.0 - smoothstep(0.92, 1.0, lum))
        return min(max((shad * s.shadowWeight + mid * s.midtoneWeight + high * s.highlightWeight) * roll, 0.02), 1.30)
    }

    private static func quintic(_ x: Double, _ y: Double, _ seed: UInt32) -> Double {
        let ix = floor(x), iy = floor(y)
        let fx = x - ix, fy = y - iy
        let ux = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
        let uy = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
        let a = hash(Int(ix), Int(iy), seed), b = hash(Int(ix) + 1, Int(iy), seed)
        let c = hash(Int(ix), Int(iy) + 1, seed), d = hash(Int(ix) + 1, Int(iy) + 1, seed)
        return (a + (b - a) * ux) + ((c + (d - c) * ux) - (a + (b - a) * ux)) * uy - 0.5
    }

    private static func hash(_ x: Int, _ y: Int, _ seed: UInt32) -> Double {
        var n = UInt32(truncatingIfNeeded: x) &* 1597334677 ^ UInt32(truncatingIfNeeded: y) &* 3812015801 ^ seed &* 2798796415
        n = (n ^ (n >> 15)) &* 2246822519
        n = (n ^ (n >> 13)) &* 3266489917
        return Double((n ^ (n >> 16)) & 0x00FFFFFF) / Double(0x01000000)
    }

    private static func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let t = min(max((x - e0) / max(e1 - e0, 1e-5), 0), 1)
        return t * t * (3.0 - 2.0 * t)
    }

    private static func linToSRGB(_ c: Double) -> Double {
        let v = max(c, 0)
        return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1.0 / 2.4) - 0.055
    }

    private static func srgbToLin(_ c: Double) -> Double {
        let v = max(c, 0)
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
}
