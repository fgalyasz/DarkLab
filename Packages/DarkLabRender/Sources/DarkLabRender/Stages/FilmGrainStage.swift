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
        let resScale = Double(max(min(w, h), 512)) / 1440.0
        let period = max((0.85 + (3.6 - 0.85) * min(max(settings.size, 0), 1)) * resScale, 0.45)
        let offX = Double(settings.seed % 997) * 13.7
        let offY = Double((settings.seed / 997) % 997) * 17.3
        for y in 0..<h {
            for x in 0..<w {
                let iIdx = y * inStride + x * 4
                let oIdx = y * outStride + x * 4
                let r = Double(inPtr[iIdx]), g = Double(inPtr[iIdx + 1]), b = Double(inPtr[iIdx + 2])
                let u = (Double(x) + offX) / period, v = (Double(y) + offY) / period
                let n1 = quintic(u * 1.35, v * 1.35, settings.seed)
                let n2 = quintic((u * 0.7986 - v * 0.6018) * 0.92, (u * 0.6018 + v * 0.7986) * 0.92, settings.seed ^ 0x9E3779B9)
                let n3 = quintic((u * 0.2924 - v * 0.9563) * 0.46, (u * 0.9563 + v * 0.2924) * 0.46, settings.seed ^ 0x517CC1B7)
                let clump = 1.0 + (0.55 + 1.25 * (n3 + 0.5) - 1.0) * min(max(settings.roughness, 0), 1)
                let mono = (n1 * 0.54 + n2 * 0.34 + n3 * 0.22) * clump
                let sr = linToSRGB(r), sg = linToSRGB(g), sb = linToSRGB(b)
                let lum = min(max(0.2126 * sr + 0.7152 * sg + 0.0722 * sb, 0), 1)
                let env = grainEnv(lum: lum, s: settings)
                let str = settings.amount * (0.28 + 0.16 * settings.roughness) * env
                outPtr[oIdx] = Float16(srgbToLin(min(max(sr + mono * str, 0), 1)))
                outPtr[oIdx + 1] = Float16(srgbToLin(min(max(sg + mono * str, 0), 1)))
                outPtr[oIdx + 2] = Float16(srgbToLin(min(max(sb + mono * str, 0), 1)))
                outPtr[oIdx + 3] = inPtr[iIdx + 3]
            }
        }
    }

    private static func grainEnv(lum: Double, s: FilmGrainSettings) -> Double {
        let shad = max(0, 1.0 - lum * 2.5)
        let high = max(0, (lum - 0.6) * 2.5)
        let mid = max(0, 1.0 - shad - high)
        let roll = smoothstep(0, 0.04, lum) * (1.0 - smoothstep(0.95, 1.0, lum))
        return min(max((shad * s.shadowWeight + mid * s.midtoneWeight + high * s.highlightWeight) * roll, 0.02), 1.25)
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
