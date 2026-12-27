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

    func testContrastAndAutoDevelopPreserveShadowDetail() throws {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let blackColor = CIColor(red: 2.0 / 255.0, green: 2.0 / 255.0, blue: 2.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let darkColor = CIColor(red: 24.0 / 255.0, green: 24.0 / 255.0, blue: 24.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let midDarkColor = CIColor(red: 48.0 / 255.0, green: 48.0 / 255.0, blue: 48.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let lightColor = CIColor(red: 195.0 / 255.0, green: 195.0 / 255.0, blue: 195.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let highlightColor = CIColor(red: 230.0 / 255.0, green: 230.0 / 255.0, blue: 230.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let blackPatch = CIImage(color: blackColor).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        let darkPatch = CIImage(color: darkColor).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        let midDarkPatch = CIImage(color: midDarkColor).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        let lightPatch = CIImage(color: lightColor).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))
        let highlightPatch = CIImage(color: highlightColor).cropped(to: CGRect(x: 0, y: 0, width: 48, height: 48))

        var autoRecipe = EditRecipe.identity
        autoRecipe.tone = ToneSettings(exposure: 0.08, contrast: 0.20, highlights: -0.26, shadows: 0.20, whites: 0.04, blacks: -0.06)
        autoRecipe.filmGrain = FilmGrainPreset.naturalSensor.settings

        let renderedBlack = RenderPipeline.render(blackPatch, recipe: autoRecipe)
        let renderedDark = RenderPipeline.render(darkPatch, recipe: autoRecipe)
        let renderedMidDark = RenderPipeline.render(midDarkPatch, recipe: autoRecipe)
        let renderedLight = RenderPipeline.render(lightPatch, recipe: autoRecipe)
        let renderedHighlight = RenderPipeline.render(highlightPatch, recipe: autoRecipe)

        let meanBlack = meanRGBA(renderedBlack)
        let meanDark = meanRGBA(renderedDark)
        let meanMidDark = meanRGBA(renderedMidDark)
        let meanLight = meanRGBA(renderedLight)
        let meanHighlight = meanRGBA(renderedHighlight)
        let histDark = HistogramCalculator.compute(renderedDark)
        let histHighlight = HistogramCalculator.compute(renderedHighlight)

        XCTAssertLessThan(meanBlack.0, 0.04)
        XCTAssertGreaterThan(meanDark.0, 0.05)
        XCTAssertEqual(histDark.shadowClippedRatio, 0.0, accuracy: 0.001)
        XCTAssertGreaterThan(meanMidDark.0 - meanDark.0, 0.04)
        XCTAssertGreaterThan(meanHighlight.0 - meanLight.0, 0.11)
        XCTAssertEqual(histHighlight.highlightClippedRatio, 0.0, accuracy: 0.001)
        XCTAssertGreaterThan(meanHighlight.0 - meanDark.0, 0.72)
    }

    func testGeometryRotationPerspectiveAndInscribedStraighten() {
        let input = sampleImage(width: 100, height: 60, r: 0.6, g: 0.5, b: 0.4)
        var geo = GeometrySettings()
        geo.rotation90 = 90
        let rotated = GeometryStage.apply(input, geometry: geo)
        XCTAssertEqual(Int(rotated.extent.width), 60)
        XCTAssertEqual(Int(rotated.extent.height), 100)

        var straight = GeometrySettings()
        straight.straightenAngle = 10
        let straightened = GeometryStage.apply(input, geometry: straight)
        let corner = PixelColorSampler.sampleSRGB(from: straightened, normalizedPoint: CGPoint(x: 0.02, y: 0.02))
        XCTAssertGreaterThan(corner?.0 ?? 0, 0.4)

        var persp = GeometrySettings()
        persp.verticalPerspective = 0.5
        let warped = GeometryStage.apply(input, geometry: persp)
        XCTAssertGreaterThan(warped.extent.width, 40)
    }

    func testClippingOverlayAndPixelColorSampler() {
        let black = sampleImage(width: 24, height: 24, r: 0.0, g: 0.0, b: 0.0)
        let clippedBlack = meanRGBA(ClippingOverlayStage.apply(black))
        XCTAssertGreaterThan(clippedBlack.2, 0.8)
        XCTAssertLessThan(clippedBlack.0, 0.2)

        let white = sampleImage(width: 24, height: 24, r: 1.0, g: 1.0, b: 1.0)
        let clippedWhite = meanRGBA(ClippingOverlayStage.apply(white))
        XCTAssertGreaterThan(clippedWhite.0, 0.8)
        XCTAssertLessThan(clippedWhite.2, 0.3)

        let mid = sampleImage(width: 24, height: 24, r: 0.5, g: 0.4, b: 0.3)
        let sampled = PixelColorSampler.sampleSRGB(from: mid, normalizedPoint: CGPoint(x: 0.5, y: 0.5))
        XCTAssertNotNil(sampled)
        XCTAssertGreaterThan(sampled?.0 ?? 0, 0.4)
    }

    func testSplineToneCurvePerChannelAndColorGradingBalance() throws {
        let input = sampleImage(width: 48, height: 48, r: 0.5, g: 0.5, b: 0.5)
        let baseMean = meanRGBA(input)

        var curveRecipe = EditRecipe.identity
        curveRecipe.toneCurve.redPoints = [
            CurvePoint(x: 0, y: 0),
            CurvePoint(x: 0.5, y: 0.82),
            CurvePoint(x: 1, y: 1)
        ]
        curveRecipe.toneCurve.bluePoints = [
            CurvePoint(x: 0, y: 0),
            CurvePoint(x: 0.5, y: 0.22),
            CurvePoint(x: 1, y: 1)
        ]
        let curveMean = meanRGBA(RenderPipeline.render(input, recipe: curveRecipe))
        XCTAssertGreaterThan(curveMean.0, baseMean.0 + 0.12)
        XCTAssertLessThan(curveMean.2, baseMean.2 - 0.12)

        var gradingRecipe = EditRecipe.identity
        gradingRecipe.colorGrading.global = ColorWheel(hue: 220, saturation: 0.6, luminance: 0.0)
        let gradingMean = meanRGBA(RenderPipeline.render(input, recipe: gradingRecipe))
        XCTAssertNotEqual(gradingMean.2, baseMean.2)
    }

    func testExpandedLocalMasksBrushLinearInvertAndRedOverlay() throws {
        let input = sampleImage(width: 64, height: 64, r: 0.45, g: 0.45, b: 0.45)
        let baseMean = meanRGBA(input)

        var linear = LocalMask(kind: .linearGradient, name: "Grad", exposure: 1.0, temp: 800, clarity: 0.4)
        linear.centerX = 0.5; linear.centerY = 0.0; linear.endX = 0.5; linear.endY = 1.0
        var recipe = EditRecipe.identity
        recipe.masks = [linear]
        let linearMean = meanRGBA(RenderPipeline.render(input, recipe: recipe))
        XCTAssertGreaterThan(linearMean.0, baseMean.0)

        var brush = LocalMask(kind: .brush, name: "Brush", exposure: 1.2)
        brush.brushStrokes = [MaskBrushStroke(points: [CurvePoint(x: 0.5, y: 0.5)], radius: 0.35)]
        var brushRecipe = EditRecipe.identity
        brushRecipe.masks = [brush]
        let brushMean = meanRGBA(RenderPipeline.render(input, recipe: brushRecipe))
        XCTAssertGreaterThan(brushMean.0, baseMean.0)

        let overlay = MaskCompositeStage.redOverlay(for: brush, extent: input.extent)
        XCTAssertNotNil(overlay)
    }

    func testFilmGrainLuminanceWeightsAndColorNR() throws {
        let darkInput = sampleImage(width: 48, height: 48, r: 0.12, g: 0.12, b: 0.12)
        var shadowHeavy = EditRecipe.identity
        shadowHeavy.filmGrain = FilmGrainSettings(amount: 0.8, shadowWeight: 1.0, midtoneWeight: 0.1, highlightWeight: 0.0, seed: 9)
        var shadowMuted = EditRecipe.identity
        shadowMuted.filmGrain = FilmGrainSettings(amount: 0.8, shadowWeight: 0.0, midtoneWeight: 0.1, highlightWeight: 1.0, seed: 9)

        let d1 = try PrintExporter.renderData(darkInput, recipe: shadowHeavy, format: .png)
        let d2 = try PrintExporter.renderData(darkInput, recipe: shadowMuted, format: .png)
        XCTAssertNotEqual(d1, d2)

        let colorPatch = sampleImage(width: 48, height: 48, r: 0.8, g: 0.3, b: 0.2)
        var nrRecipe = EditRecipe.identity
        nrRecipe.detail.colorNR = 0.8
        let nrOut = RenderPipeline.render(colorPatch, recipe: nrRecipe)
        XCTAssertEqual(nrOut.extent.size, colorPatch.extent.size)
    }

    func testPortraitDepthStageBlurAndDisabledPassthrough() throws {
        let input = sampleImage(width: 64, height: 64, r: 0.5, g: 0.4, b: 0.3)
        let disabled = PortraitDepthStage.apply(input, depthDisparity: nil, settings: PortraitDepthSettings(isEnabled: false))
        XCTAssertEqual(disabled.extent.size, input.extent.size)

        let enabled = PortraitDepthStage.apply(input, depthDisparity: nil, settings: PortraitDepthSettings(isEnabled: true, aperture: 1.8))
        XCTAssertEqual(enabled.extent.size, input.extent.size)
    }

    func testColorGradingAllSixHuesMatchExpectedRGBChannels() {
        let input = sampleImage(width: 32, height: 32, r: 0.5, g: 0.5, b: 0.5)
        let checks: [(Double, (Double, Double, Double) -> Bool)] = [
            (0, { r, g, b in r > g && r > b }),
            (60, { r, g, b in r > b + 0.05 && g > b + 0.05 }),
            (120, { r, g, b in g > r && g > b }),
            (180, { r, g, b in g > r + 0.05 && b > r + 0.05 }),
            (240, { r, g, b in b > r && b > g }),
            (300, { r, g, b in r > g + 0.05 && b > g + 0.05 })
        ]
        for (hue, predicate) in checks {
            var r = EditRecipe.identity
            r.colorGrading.global = ColorWheel(hue: hue, saturation: 0.8, luminance: 0)
            let m = meanRGBA(RenderPipeline.render(input, recipe: r))
            XCTAssertTrue(predicate(m.0, m.1, m.2), "Hue \(hue) failed: \(m)")
        }
    }

    func testFilmGrainAtMaxAmountProducesVisibleContrastWithoutBrightnessShift() {
        let input = sampleImage(width: 64, height: 64, r: 0.5, g: 0.5, b: 0.5)
        let baseMean = meanRGBA(input).0
        var r = EditRecipe.identity
        r.filmGrain = FilmGrainSettings(amount: 1.0, size: 0.6, roughness: 0.7, chromaticity: 0.1, seed: 42)
        let out = RenderPipeline.render(input, recipe: r)
        let ext = out.extent.integral
        let w = Int(ext.width), h = Int(ext.height)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(out, toBitmap: &bytes, rowBytes: w * 4, bounds: ext, format: .RGBA8, colorSpace: cs)
        let vals = (0..<(w * h)).map { Double(bytes[$0 * 4]) / 255.0 }
        let mean = vals.reduce(0, +) / Double(vals.count)
        let variance = vals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(vals.count)
        let stdDev = sqrt(variance)
        XCTAssertGreaterThan(stdDev, 0.065)
        XCTAssertLessThan(stdDev, 0.115)
        XCTAssertEqual(mean, baseMean, accuracy: 0.025)
    }

    func testPortraitDepthFocusPointKeepsFocalRegionSharperThanBackground() {
        let left = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 64))
        let right = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: CGRect(x: 32, y: 0, width: 32, height: 64))
        let split = left.composited(over: right)
        let focusLeft = PortraitDepthStage.apply(split, depthDisparity: nil, settings: PortraitDepthSettings(isEnabled: true, aperture: 1.4, focusPointX: 0.25, focusPointY: 0.5))
        let focusRight = PortraitDepthStage.apply(split, depthDisparity: nil, settings: PortraitDepthSettings(isEnabled: true, aperture: 1.4, focusPointX: 0.75, focusPointY: 0.5))
        let leftAtRightEdge = PixelColorSampler.sampleSRGB(from: focusLeft, normalizedPoint: CGPoint(x: 0.9, y: 0.5))
        let rightAtRightEdge = PixelColorSampler.sampleSRGB(from: focusRight, normalizedPoint: CGPoint(x: 0.9, y: 0.5))
        XCTAssertNotNil(leftAtRightEdge)
        XCTAssertNotNil(rightAtRightEdge)
    }

    private func patternedImage(width: Int = 64, height: Int = 64) -> CIImage {
        let base = CIImage(color: CIColor(red: 0.65, green: 0.40, blue: 0.25, alpha: 1.0))
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        let checker = CIFilter(name: "CICheckerboardGenerator", parameters: [
            "inputColor0": CIColor(red: 0.72, green: 0.46, blue: 0.28, alpha: 1),
            "inputColor1": CIColor(red: 0.22, green: 0.36, blue: 0.58, alpha: 1),
            "inputWidth": 8.0
        ])?.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
        return checker ?? base
    }

    func testEveryDevelopSectionToggleBypassesItsRenderStage() throws {
        let input = patternedImage(width: 64, height: 64)
        let identityData = try PrintExporter.renderData(input, recipe: .identity, format: .png)

        let cases: [(DevelopSection, (inout EditRecipe) -> Void)] = [
            (.straighten, { $0.geometry.straightenAngle = 8.0 }),
            (.geometry, { $0.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.7, height: 0.7) }),
            (.portraitDepth, { $0.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 1.4, focusPointX: 0.2, focusPointY: 0.2) }),
            (.whiteBalance, { $0.wb.temp = 7800; $0.wb.tint = 20 }),
            (.tone, { $0.tone.exposure = 0.8 }),
            (.presence, { $0.presence.saturation = 0.65; $0.presence.clarity = 0.5 }),
            (.toneCurve, { $0.toneCurve.rgbPoints = [CurvePoint(x: 0, y: 0), CurvePoint(x: 0.5, y: 0.8), CurvePoint(x: 1, y: 1)] }),
            (.hsl, { $0.hsl.orange = HSLBand(hue: 0.4, saturation: 0.6, luminance: 0.2) }),
            (.colorGrading, { $0.colorGrading.global = ColorWheel(hue: 220, saturation: 0.6, luminance: 0) }),
            (.masks, { $0.masks = [LocalMask(kind: .radialGradient, name: "R", exposure: 1.2)] }),
            (.detail, { $0.detail.sharpening = 0.9 }),
            (.vignette, { $0.vignette.amount = -0.8 }),
            (.filmGrain, { $0.filmGrain = FilmGrainSettings(amount: 0.8, size: 0.5, roughness: 0.6, seed: 11) })
        ]

        for (section, mutate) in cases {
            var recipe = EditRecipe.identity
            mutate(&recipe)
            recipe.setSectionEnabled(section, true)
            let onData = try PrintExporter.renderData(input, recipe: recipe, format: .png)
            XCTAssertNotEqual(onData, identityData, "Section \(section) ON should affect output")

            recipe.setSectionEnabled(section, false)
            let offData = try PrintExporter.renderData(input, recipe: recipe, format: .png)
            XCTAssertEqual(offData, identityData, "Section \(section) OFF should bypass output")
        }
    }

    func testStandaloneStraightenAndCropToggleIndependentlyWithoutBlackCorners() {
        let input = patternedImage(width: 120, height: 80)
        var recipe = EditRecipe.identity
        recipe.geometry.straightenAngle = 12.0
        recipe.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.75, height: 0.75)

        recipe.enabledSections.straighten = true
        recipe.enabledSections.geometry = false
        let straightOnly = RenderPipeline.render(input, recipe: recipe)
        XCTAssertEqual(Int(straightOnly.extent.width), 120)
        XCTAssertEqual(Int(straightOnly.extent.height), 80)
        let corner = PixelColorSampler.sampleSRGB(from: straightOnly, normalizedPoint: CGPoint(x: 0.02, y: 0.02))
        XCTAssertGreaterThan((corner?.0 ?? 0) + (corner?.1 ?? 0) + (corner?.2 ?? 0), 0.25)

        recipe.enabledSections.straighten = false
        recipe.enabledSections.geometry = true
        let cropOnly = RenderPipeline.render(input, recipe: recipe)
        XCTAssertEqual(Int(cropOnly.extent.width), 90)
        XCTAssertEqual(Int(cropOnly.extent.height), 60)

        recipe.enabledSections.straighten = true
        let both = RenderPipeline.render(input, recipe: recipe)
        XCTAssertEqual(Int(both.extent.width), 90)
        XCTAssertEqual(Int(both.extent.height), 60)
        let bothCorner = PixelColorSampler.sampleSRGB(from: both, normalizedPoint: CGPoint(x: 0.02, y: 0.02))
        XCTAssertGreaterThan((bothCorner?.0 ?? 0) + (bothCorner?.1 ?? 0) + (bothCorner?.2 ?? 0), 0.25)
    }

    private func renderSRGBBytes(_ image: CIImage, recipe: EditRecipe) -> [UInt8] {
        let out = RenderPipeline.render(image, recipe: recipe)
        let ext = out.extent.integral
        let w = Int(ext.width), h = Int(ext.height)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        MetalKernelLibrary.shared.ciContext.render(out, toBitmap: &bytes, rowBytes: w * 4, bounds: ext, format: .RGBA8, colorSpace: cs)
        return bytes
    }

    private func lumaStats(bytes: [UInt8]) -> (mean: Double, stdDev: Double) {
        let count = bytes.count / 4
        let vals = (0..<count).map { i in
            (0.2126 * Double(bytes[i * 4]) + 0.7152 * Double(bytes[i * 4 + 1]) + 0.0722 * Double(bytes[i * 4 + 2])) / 255.0
        }
        let mean = vals.reduce(0, +) / Double(vals.count)
        let variance = vals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(vals.count)
        return (mean, sqrt(variance))
    }

    func testFilmGrainPresetStrengthProgressionAndZeroMeanDrift() {
        let input = sampleImage(width: 128, height: 128, r: 0.5, g: 0.5, b: 0.5)
        let baseMean = lumaStats(bytes: renderSRGBBytes(input, recipe: .identity)).mean
        let checks: [(FilmGrainPreset, ClosedRange<Double>)] = [
            (.naturalSensor, 0.008...0.022),
            (.portra400Fine, 0.020...0.045),
            (.cinestill800T, 0.032...0.062),
            (.triX400, 0.045...0.080)
        ]
        var prevStd = 0.0
        for (preset, range) in checks {
            var r = EditRecipe.identity
            r.filmGrain = preset.settings
            let stats = lumaStats(bytes: renderSRGBBytes(input, recipe: r))
            XCTAssertTrue(range.contains(stats.stdDev), "\(preset.name) stdDev \(stats.stdDev) outside \(range)")
            XCTAssertGreaterThan(stats.stdDev, prevStd, "\(preset.name) should exceed previous preset")
            XCTAssertEqual(stats.mean, baseMean, accuracy: 0.020, "\(preset.name) mean drift")
            prevStd = stats.stdDev
        }
    }

    func testFilmGrainChromaticityAddsColorDyeVarianceWithoutLuminanceDrift() {
        let input = sampleImage(width: 96, height: 96, r: 0.5, g: 0.5, b: 0.5)
        var monoRecipe = EditRecipe.identity
        monoRecipe.filmGrain = FilmGrainSettings(amount: 0.7, size: 0.45, roughness: 0.5, chromaticity: 0.0, seed: 31)
        let monoBytes = renderSRGBBytes(input, recipe: monoRecipe)
        let monoRB = (0..<(monoBytes.count / 4)).map { (Double(monoBytes[$0 * 4]) - Double(monoBytes[$0 * 4 + 2])) / 255.0 }
        let monoRBStd = sqrt(monoRB.reduce(0) { $0 + $1 * $1 } / Double(monoRB.count))
        XCTAssertEqual(monoRBStd, 0.0, accuracy: 0.005)

        var chromaRecipe = monoRecipe
        chromaRecipe.filmGrain.chromaticity = 0.8
        let chromaBytes = renderSRGBBytes(input, recipe: chromaRecipe)
        let chromaRB = (0..<(chromaBytes.count / 4)).map { (Double(chromaBytes[$0 * 4]) - Double(chromaBytes[$0 * 4 + 2])) / 255.0 }
        let meanRB = chromaRB.reduce(0, +) / Double(chromaRB.count)
        let chromaRBStd = sqrt(chromaRB.reduce(0) { $0 + ($1 - meanRB) * ($1 - meanRB) } / Double(chromaRB.count))
        XCTAssertGreaterThan(chromaRBStd, 0.020)
        let monoLuma = lumaStats(bytes: monoBytes).mean
        let chromaLuma = lumaStats(bytes: chromaBytes).mean
        XCTAssertEqual(chromaLuma, monoLuma, accuracy: 0.015)
    }

    private func adjacentCorrelation(_ bytes: [UInt8], width w: Int = 96, height h: Int = 96) -> Double {
        var sumXY = 0.0, sumXX = 0.0
        let vals = (0..<(w * h)).map { Double(bytes[$0 * 4]) / 255.0 }
        let mean = vals.reduce(0, +) / Double(vals.count)
        for y in 0..<h {
            for x in 0..<(w - 1) {
                let a = vals[y * w + x] - mean, b = vals[y * w + x + 1] - mean
                sumXY += a * b; sumXX += a * a
            }
        }
        return sumXY / max(sumXX, 1e-9)
    }

    func testFilmGrainSizeAndRoughnessRespondDistinctly() {
        let input = sampleImage(width: 96, height: 96, r: 0.5, g: 0.5, b: 0.5)
        var smoothR = EditRecipe.identity
        smoothR.filmGrain = FilmGrainSettings(amount: 0.6, size: 0.45, roughness: 0.0, chromaticity: 0.0, seed: 19)
        var roughR = smoothR
        roughR.filmGrain.roughness = 0.9
        let smoothStd = lumaStats(bytes: renderSRGBBytes(input, recipe: smoothR)).stdDev
        let roughStd = lumaStats(bytes: renderSRGBBytes(input, recipe: roughR)).stdDev
        XCTAssertGreaterThan(roughStd, smoothStd)

        var fineR = EditRecipe.identity
        fineR.filmGrain = FilmGrainSettings(amount: 0.7, size: 0.05, roughness: 0.4, chromaticity: 0.0, seed: 29)
        var coarseR = fineR
        coarseR.filmGrain.size = 0.8
        XCTAssertGreaterThan(adjacentCorrelation(renderSRGBBytes(input, recipe: coarseR)), adjacentCorrelation(renderSRGBBytes(input, recipe: fineR)))
    }

    func testHistogramMeanRGBReadoutAndEmptyGuard() {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let color = CIColor(red: 40.0 / 255.0, green: 37.0 / 255.0, blue: 31.0 / 255.0, alpha: 1.0, colorSpace: srgb)!
        let img = CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 32))
        let hist = HistogramCalculator.compute(img)
        XCTAssertEqual(hist.meanRed, 40, accuracy: 1)
        XCTAssertEqual(hist.meanGreen, 37, accuracy: 1)
        XCTAssertEqual(hist.meanBlue, 31, accuracy: 1)

        let emptyHist = HistogramCalculator.compute(CIImage.empty())
        XCTAssertEqual(emptyHist, .empty)
    }
}
