import CoreImage
import XCTest
@testable import DarkLabCore
@testable import DarkLabRender

final class DarkLabRenderTests: XCTestCase {
    private func sampleImage(width: Int = 64, height: Int = 64, r: CGFloat = 0.5, g: CGFloat = 0.4, b: CGFloat = 0.3) -> CIImage {
        CIImage(color: CIColor(red: r, green: g, blue: b, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
    }

    private func meanRGBA(_ image: CIImage) -> (Double, Double, Double) {
        let ext = image.extent.integral
        let w = Int(ext.width), h = Int(ext.height)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(image, toBitmap: &bytes, rowBytes: w * 4, bounds: ext, format: .RGBA8, colorSpace: cs)
        var sr = 0.0, sg = 0.0, sb = 0.0
        for i in 0..<(w * h) {
            sr += Double(bytes[i * 4]); sg += Double(bytes[i * 4 + 1]); sb += Double(bytes[i * 4 + 2])
        }
        let n = Double(w * h) * 255.0
        return (sr / n, sg / n, sb / n)
    }

    func testIdentityPipelinePreservesExtent() {
        let input = sampleImage(width: 80, height: 60)
        let out = RenderPipeline.render(input, recipe: .identity)
        XCTAssertEqual(Int(out.extent.width), 80)
        XCTAssertEqual(Int(out.extent.height), 60)
    }

    func testExposureAndWhiteBalanceShift() {
        let input = sampleImage()
        let baseMean = meanRGBA(input)
        var recipe = EditRecipe.identity
        recipe.tone.exposure = 1.0
        recipe.wb.temp = 7000
        let out = RenderPipeline.render(input, recipe: recipe)
        let outMean = meanRGBA(out)
        XCTAssertGreaterThan(outMean.0, baseMean.0)
    }

    func testFilmGrainDeterminismAndVariance() throws {
        let input = sampleImage(width: 64, height: 64, r: 0.45, g: 0.45, b: 0.45)
        var r1 = EditRecipe.identity
        r1.filmGrain = FilmGrainSettings(amount: 0.6, size: 0.4, roughness: 0.5, seed: 77)
        let data1 = try PrintExporter.renderData(input, recipe: r1, format: .png)
        let data2 = try PrintExporter.renderData(input, recipe: r1, format: .png)
        XCTAssertEqual(data1, data2)

        let idData = try PrintExporter.renderData(input, recipe: .identity, format: .png)
        XCTAssertNotEqual(data1, idData)
    }

    func testHSLAndColorGradingMetalKernels() {
        let input = sampleImage(width: 48, height: 48, r: 0.7, g: 0.3, b: 0.1)
        var r = EditRecipe.identity
        r.hsl.orange = HSLBand(hue: 0.3, saturation: 0.4, luminance: 0.2)
        r.colorGrading.midtones = ColorWheel(hue: 210, saturation: 0.35, luminance: 0)
        let out = RenderPipeline.render(input, recipe: r)
        XCTAssertEqual(Int(out.extent.width), 48)
        XCTAssertNotEqual(meanRGBA(out).2, meanRGBA(input).2)
    }

    func testHistogramAndPrintExporterFormats() throws {
        let input = sampleImage(width: 64, height: 64)
        let hist = HistogramCalculator.compute(input)
        XCTAssertEqual(hist.red.count, 256)
        XCTAssertEqual(hist.red.reduce(0, +), 64 * 64)

        for fmt in [ExportImageFormat.jpeg, .heif, .tiff, .png] {
            let data = try PrintExporter.renderData(input, recipe: .identity, format: fmt)
            XCTAssertGreaterThan(data.count, 100)
        }
        XCTAssertThrowsError(try PrintExporter.renderData(CIImage.empty(), recipe: .identity, format: .jpeg))
    }

    func testDehazeAndPositiveHighlightsChangeRenderedOutput() throws {
        let input = sampleImage(width: 48, height: 48, r: 0.55, g: 0.50, b: 0.45)
        let baseData = try PrintExporter.renderData(input, recipe: .identity, format: .png)

        var dehazeRecipe = EditRecipe.identity
        dehazeRecipe.presence.dehaze = 0.65
        let dehazeData = try PrintExporter.renderData(input, recipe: dehazeRecipe, format: .png)
        XCTAssertNotEqual(dehazeData, baseData)

        var highRecipe = EditRecipe.identity
        highRecipe.tone.highlights = 0.70
        let highData = try PrintExporter.renderData(input, recipe: highRecipe, format: .png)
        XCTAssertNotEqual(highData, baseData)
    }
}
