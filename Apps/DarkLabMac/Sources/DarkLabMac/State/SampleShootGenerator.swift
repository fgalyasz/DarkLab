import CoreGraphics
import CoreImage
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import Foundation

public enum SampleShootGenerator {
    public static func ensureDemoShoot() -> [PhotoAssetItem] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("DarkLabDemoShoot", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let specs: [(String, CIColor, CIColor, Double)] = [
            ("Demo_01_Portrait_Warm.jpg", CIColor(red: 0.78, green: 0.56, blue: 0.44), CIColor(red: 0.18, green: 0.22, blue: 0.30), 0),
            ("Demo_02_Portrait_Cool.jpg", CIColor(red: 0.58, green: 0.60, blue: 0.68), CIColor(red: 0.12, green: 0.18, blue: 0.28), 0),
            ("Demo_03_Golden_Landscape.jpg", CIColor(red: 0.88, green: 0.62, blue: 0.28), CIColor(red: 0.18, green: 0.35, blue: 0.48), 2.5),
            ("Demo_04_Backlit_Street.jpg", CIColor(red: 0.24, green: 0.22, blue: 0.26), CIColor(red: 0.92, green: 0.85, blue: 0.74), 0),
            ("Demo_05_Burst_A.jpg", CIColor(red: 0.66, green: 0.54, blue: 0.48), CIColor(red: 0.22, green: 0.28, blue: 0.34), 0),
            ("Demo_06_Burst_B.jpg", CIColor(red: 0.68, green: 0.55, blue: 0.49), CIColor(red: 0.22, green: 0.28, blue: 0.34), 0)
        ]
        var items: [PhotoAssetItem] = []
        let now = Date()
        for (idx, spec) in specs.enumerated() {
            let url = dir.appendingPathComponent(spec.0)
            if !FileManager.default.fileExists(atPath: url.path) {
                writeDemoJPEG(to: url, c1: spec.1, c2: spec.2, tilt: spec.3, sharp: idx != 4)
            }
            let recipe = (try? SidecarRecipeStore.load(for: url)) != nil
            items.append(PhotoAssetItem(
                id: "demo:\(spec.0)",
                filename: spec.0,
                creationDate: now.addingTimeInterval(Double(-idx * 2)),
                modificationDate: now,
                pixelWidth: 1600,
                pixelHeight: 1200,
                isFavorite: idx == 0,
                isProRAW: idx == 2,
                isHEIC: idx != 2,
                hasDarkLabEdits: recipe,
                localURL: url
            ))
        }
        return items
    }

    private static func writeDemoJPEG(to url: URL, c1: CIColor, c2: CIColor, tilt: Double, sharp: Bool) {
        let extent = CGRect(x: 0, y: 0, width: 1600, height: 1200)
        let grad = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 1200),
            "inputPoint1": CIVector(x: 1600, y: 0),
            "inputColor0": c1,
            "inputColor1": c2
        ])!.outputImage!.cropped(to: extent)
        let subject = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: 800, y: 650),
            "inputRadius0": 80.0,
            "inputRadius1": 340.0,
            "inputColor0": c1,
            "inputColor1": CIColor.clear
        ])!.outputImage!.cropped(to: extent)
        var composed = subject.composited(over: grad)
        if !sharp, let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: composed, kCIInputRadiusKey: 8.0])?.outputImage {
            composed = blur.cropped(to: extent)
        }
        let cs = CGColorSpace(name: CGColorSpace.displayP3)!
        if let data = MetalKernelLibrary.shared.ciContext.jpegRepresentation(of: composed, colorSpace: cs, options: [:]) {
            try? data.write(to: url, options: .atomic)
        }
    }
}
