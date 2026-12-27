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

    func testHorizonStraightenDetectorDetectsAndLevelsTiltedHorizon() throws {
        let uniform = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
            .cropped(to: CGRect(x: 0, y: 0, width: 128, height: 128))
        let uniformCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(uniform, from: uniform.extent))
        XCTAssertNil(HorizonStraightenDetector.detectAngle(in: uniformCG))

        let ext = CGRect(x: 0, y: 0, width: 320, height: 240)
        let sky = CIImage(color: CIColor(red: 0.35, green: 0.60, blue: 0.92, alpha: 1))
            .cropped(to: CGRect(x: -100, y: 120, width: 520, height: 220))
        let ground = CIImage(color: CIColor(red: 0.20, green: 0.35, blue: 0.16, alpha: 1))
            .cropped(to: CGRect(x: -100, y: -100, width: 520, height: 220))
        let scene = sky.composited(over: ground)
        let rad = 8.0 * Double.pi / 180.0
        let tilted = scene.transformed(
            by: CGAffineTransform(translationX: 160, y: 120)
                .rotated(by: rad)
                .translatedBy(x: -160, y: -120)
        ).cropped(to: ext)
        let tiltedCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(tilted, from: ext))
        let detected = try XCTUnwrap(HorizonStraightenDetector.detectAngle(in: tiltedCG))
        XCTAssertGreaterThan(abs(detected), 3.0)

        var geo = GeometrySettings()
        geo.straightenAngle = detected
        let leveled = GeometryStage.apply(tilted, geometry: geo, applyStraighten: true, applyCropAndTransform: false)
        let leveledCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(leveled, from: leveled.extent))
        let residual = HorizonStraightenDetector.detectAngle(in: leveledCG) ?? 0
        XCTAssertLessThan(abs(residual), 2.5)
    }

    func testCullMetricExtractorMeasuresExposureContrastAndSimilarity() async throws {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let darkCI = CIImage(color: CIColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1, colorSpace: srgb)!).cropped(to: CGRect(x: 0, y: 0, width: 96, height: 96))
        let darkCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(darkCI, from: darkCI.extent))
        let mDark = await CullMetricExtractor.analyze(cgImage: darkCG)
        XCTAssertGreaterThan(mDark.shadowClippedRatio, 0.90)
        XCTAssertLessThan(mDark.meanLuminance, 0.05)
        XCTAssertLessThan(mDark.contrastScore, 0.15)

        let brightCI = CIImage(color: CIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1, colorSpace: srgb)!).cropped(to: CGRect(x: 0, y: 0, width: 96, height: 96))
        let brightCG = try XCTUnwrap(MetalKernelLibrary.shared.ciContext.createCGImage(brightCI, from: brightCI.extent))
        let mBright = await CullMetricExtractor.analyze(cgImage: brightCG)
        XCTAssertGreaterThan(mBright.highlightClippedRatio, 0.90)
        XCTAssertGreaterThan(mBright.meanLuminance, 0.95)

        let checker = makeCheckerboardCGImage(size: 128)
        let m1 = await CullMetricExtractor.analyze(cgImage: checker)
        let m2 = await CullMetricExtractor.analyze(cgImage: checker)
        XCTAssertGreaterThan(m1.contrastScore, 0.7)
        XCTAssertFalse(m1.visualSignature.isEmpty)
        XCTAssertFalse(m1.featureVector.isEmpty)
        XCTAssertGreaterThan(BurstGrouper.cosineSimilarity(m1.visualSignature, m2.visualSignature), 0.99)
        XCTAssertLessThan(BurstGrouper.cosineSimilarity(m1.visualSignature, mDark.visualSignature), 0.95)
    }
}
