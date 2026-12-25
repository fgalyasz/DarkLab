import CoreGraphics
import CoreImage
import CryptoKit
import XCTest
@testable import DarkLabCore
@testable import DarkLabAI
@testable import DarkLabRender

final class DarkLabAITests: XCTestCase {
    private func makeCheckerboardCGImage(size: Int = 128) -> CGImage {
        let checker = CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputWidth": 8.0,
            "inputColor0": CIColor.black,
            "inputColor1": CIColor.white
        ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: size, height: size))
        return MetalKernelLibrary.shared.ciContext.createCGImage(checker, from: checker.extent)!
    }

    private func makeBlurredCGImage(_ cg: CGImage) -> CGImage {
        let ci = CIImage(cgImage: cg)
        let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: ci, kCIInputRadiusKey: 6.0])!
            .outputImage!.cropped(to: ci.extent)
        return MetalKernelLibrary.shared.ciContext.createCGImage(blur, from: blur.extent)!
    }

    func testSharpVsBlurredCullMetrics() async {
        let sharp = makeCheckerboardCGImage()
        let blurred = makeBlurredCGImage(sharp)
        let mSharp = await CullMetricExtractor.analyze(cgImage: sharp)
        let mBlur = await CullMetricExtractor.analyze(cgImage: blurred)
        XCTAssertGreaterThan(mSharp.sharpnessScore, mBlur.sharpnessScore)
    }

    func testSemanticMaskAndTargetSamplerAndStyleExtractor() {
        let cg = makeCheckerboardCGImage(size: 96)
        let skyMask = SemanticMaskGenerator.generateMask(for: .sky, in: cg)
        XCTAssertNotNil(skyMask)
        let stats = SemanticTargetSampler.sample(cgImage: cg, anchor: .globalTone)
        XCTAssertGreaterThan(stats.sampleCount, 0)
        let style = ReferenceStyleExtractor.extract(from: cg, name: "Test Ref")
        XCTAssertEqual(style.name, "Test Ref")
        let anchors = CropAnchorDetector.detect(in: cg)
        XCTAssertEqual(anchors.horizonAngleDegrees, 0, accuracy: 45)
    }

    func testModelPackManagerSHA256Verification() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-models-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let mgr = ModelPackManager(rootDirectory: dir.appendingPathComponent("installed"))

        let payload = Data("valid-model-weights".utf8)
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let fileURL = dir.appendingPathComponent("weights.bin")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try payload.write(to: fileURL)

        let goodPack = ModelPackDescriptor(id: "sr-test", name: "SR", version: "2.0.0", sha256: digest, sizeMB: 1)
        try mgr.install(pack: goodPack, from: fileURL)
        XCTAssertTrue(mgr.isInstalled("sr-test"))
        try mgr.remove("sr-test")
        XCTAssertFalse(mgr.isInstalled("sr-test"))

        let badPack = ModelPackDescriptor(id: "sr-bad", name: "SR", version: "2.0.0", sha256: "0000", sizeMB: 1)
        XCTAssertThrowsError(try mgr.install(pack: badPack, from: fileURL))
    }

    func testTileBlenderAndSuperResUpscaleDimensions() {
        let w = TileBlender.hann2D(tileSize: 16)
        XCTAssertEqual(w.count, 256)
        XCTAssertGreaterThan(w[8 * 16 + 8], w[0])

        let ci = CIImage(cgImage: makeCheckerboardCGImage(size: 64))
        let up2 = TiledSuperResEngine.upscale(ci, scale: .x2, deSmartphone: true)
        XCTAssertEqual(Int(up2.extent.width), 128)
        XCTAssertEqual(Int(up2.extent.height), 128)
    }

    func testSceneStatsExtractorMeasuresDarkToneRatioAndPercentiles() throws {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let darkColor = CIColor(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let darkCI = CIImage(color: darkColor).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        let cg = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(darkCI, from: darkCI.extent))
        let stats = SceneStatsExtractor.extract(from: cg)
        XCTAssertGreaterThan(stats.darkToneRatio, 0.90)
        XCTAssertLessThan(stats.p05Luminance, 0.16)

        let brightColor = CIColor(red: 225.0 / 255.0, green: 225.0 / 255.0, blue: 225.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let brightCI = CIImage(color: brightColor).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64))
        let brightCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(brightCI, from: brightCI.extent))
        let brightStats = SceneStatsExtractor.extract(from: brightCG)
        XCTAssertGreaterThan(brightStats.brightToneRatio, 0.90)
    }
}
