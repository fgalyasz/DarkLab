import Foundation

public enum TileBlender {
    public static func hann1D(length: Int) -> [Float] {
        guard length > 1 else { return [1.0] }
        return (0..<length).map { i in
            let phase = 2.0 * Double.pi * Double(i) / Double(length - 1)
            return Float(0.5 * (1.0 - cos(phase)))
        }
    }

    public static func hann2D(tileSize: Int) -> [Float] {
        let w1 = hann1D(length: tileSize)
        var out = [Float](repeating: 0, count: tileSize * tileSize)
        for y in 0..<tileSize {
            for x in 0..<tileSize {
                out[y * tileSize + x] = w1[y] * w1[x]
            }
        }
        return out
    }
}
