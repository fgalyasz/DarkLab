import CoreImage
import Foundation
import Metal

public enum MetalComputeRunner {
    public static func run<Params>(
        _ image: CIImage,
        kernelName: String,
        params: Params
    ) -> CIImage {
        let lib = MetalKernelLibrary.shared
        guard let dev = lib.device,
              let pipeline = lib.pipeline(named: kernelName),
              let queue = dev.makeCommandQueue() else {
            return image
        }
        let extent = image.extent.integral
        let w = Int(extent.width)
        let h = Int(extent.height)
        guard w > 0, h > 0 else { return image }
        guard let inTex = makeTexture(dev: dev, w: w, h: h, usage: [.shaderRead, .shaderWrite]),
              let outTex = makeTexture(dev: dev, w: w, h: h, usage: [.shaderWrite, .shaderRead]) else {
            return image
        }
        let cs = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)!
        let shifted = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
        lib.ciContext.render(shifted, to: inTex, commandBuffer: nil, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: cs)
        guard let cb = queue.makeCommandBuffer(),
              let enc = cb.makeComputeCommandEncoder() else { return image }
        var localParams = params
        enc.setComputePipelineState(pipeline)
        enc.setTexture(inTex, index: 0)
        enc.setTexture(outTex, index: 1)
        withUnsafeBytes(of: &localParams) { raw in
            if let base = raw.baseAddress {
                enc.setBytes(base, length: raw.count, index: 0)
            }
        }
        let tg = MTLSize(width: 16, height: 16, depth: 1)
        let grid = MTLSize(width: (w + 15) / 16 * 16, height: (h + 15) / 16 * 16, depth: 1)
        enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
        enc.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        guard let ciOut = CIImage(mtlTexture: outTex, options: [.colorSpace: cs]) else { return image }
        return ciOut.transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY))
    }

    private static func makeTexture(dev: MTLDevice, w: Int, h: Int, usage: MTLTextureUsage) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        desc.usage = usage
        desc.storageMode = .private
        return dev.makeTexture(descriptor: desc)
    }
}
