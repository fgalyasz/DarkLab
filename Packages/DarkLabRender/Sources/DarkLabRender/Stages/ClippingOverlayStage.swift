import CoreImage
import Foundation

public enum ClippingOverlayStage {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedData: Data?

    public static func apply(_ image: CIImage) -> CIImage {
        let cubeData = cachedCubeData()
        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace") else { return image }
        filter.setValue(17, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage ?? image
    }

    private static func cachedCubeData() -> Data {
        cacheLock.lock()
        if let existing = cachedData {
            cacheLock.unlock()
            return existing
        }
        cacheLock.unlock()
        let built = buildCubeData(size: 17)
        cacheLock.lock()
        cachedData = built
        cacheLock.unlock()
        return built
    }

    private static func buildCubeData(size: Int) -> Data {
        var floats = [Float](repeating: 0, count: size * size * size * 4)
        var idx = 0
        for b in 0..<size {
            let fb = Float(b) / Float(size - 1)
            for g in 0..<size {
                let fg = Float(g) / Float(size - 1)
                for r in 0..<size {
                    let fr = Float(r) / Float(size - 1)
                    let maxC = max(fr, max(fg, fb))
                    let minC = min(fr, min(fg, fb))
                    if maxC <= 0.015 {
                        floats[idx] = 0.05; floats[idx + 1] = 0.35; floats[idx + 2] = 1.0
                    } else if minC >= 0.992 || maxC >= 0.995 {
                        floats[idx] = 1.0; floats[idx + 1] = 0.12; floats[idx + 2] = 0.12
                    } else {
                        floats[idx] = fr; floats[idx + 1] = fg; floats[idx + 2] = fb
                    }
                    floats[idx + 3] = 1.0
                    idx += 4
                }
            }
        }
        return floats.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
