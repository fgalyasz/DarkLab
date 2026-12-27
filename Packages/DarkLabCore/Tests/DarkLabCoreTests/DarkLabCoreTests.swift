import XCTest
@testable import DarkLabCore

final class DarkLabCoreTests: XCTestCase {
    func testRecipeCodecRoundTripAndForwardCompat() throws {
        var r = EditRecipe.identity
        r.wb = WhiteBalanceSettings(temp: 6400, tint: 12)
        r.tone.exposure = 0.75
        r.hsl.orange.saturation = 0.25
        r.colorGrading.shadows = ColorWheel(hue: 200, saturation: 0.2, luminance: -0.05)
        r.filmGrain = FilmGrainPreset.portra400Fine.settings
        r.masks = [LocalMask(kind: .subject, name: "Subject", exposure: 0.3)]
        let data = try RecipeCodec.encode(r)
        let decoded = try RecipeCodec.decode(data)
        XCTAssertEqual(decoded, r)

        let futureJSON = Data(#"{"version":"2.5","unknownFutureField":123}"#.utf8)
        let partial = try RecipeCodec.decode(futureJSON)
        XCTAssertEqual(partial.wb, WhiteBalanceSettings())
        XCTAssertEqual(partial.version, "2.5")

        XCTAssertThrowsError(try RecipeCodec.decode(Data()))
        XCTAssertThrowsError(try RecipeCodec.decode(Data("not json".utf8)))
    }

    func testHistoryStackUndoRedoAndBranching() {
        var stack = EditHistoryStack()
        XCTAssertFalse(stack.canUndo)
        XCTAssertFalse(stack.canRedo)
        var r1 = EditRecipe.identity; r1.tone.exposure = 0.5
        var r2 = r1; r2.tone.contrast = 0.2
        stack.push(r1, label: "Exposure")
        stack.push(r2, label: "Contrast")
        XCTAssertEqual(stack.undo(), r1)
        XCTAssertEqual(stack.undo(), .identity)
        XCTAssertNil(stack.undo())
        XCTAssertEqual(stack.redo(), r1)
        var r3 = r1; r3.wb.temp = 6200
        stack.push(r3, label: "WB")
        XCTAssertFalse(stack.canRedo)
        XCTAssertEqual(stack.current, r3)
        XCTAssertNil(stack.jump(to: 99))
    }

    func testSelectiveSyncAndBlend() {
        var src = EditRecipe.identity
        src.wb.temp = 6800
        src.filmGrain = FilmGrainPreset.triX400.settings
        src.geometry.straightenAngle = 3.0
        let dst = EditRecipe.identity
        let synced = RecipeSync.apply(groups: [.filmGrain], from: src, to: dst)
        XCTAssertEqual(synced.filmGrain, src.filmGrain)
        XCTAssertEqual(synced.wb, dst.wb)
        XCTAssertEqual(synced.geometry, dst.geometry)

        let half = RecipeSync.blend(from: .identity, to: src, amount: 0.5)
        XCTAssertEqual(half.wb.temp, 6150, accuracy: 0.1)
    }

    func testCullScorer500PhotosSpeedAndBlinkRejection() {
        let now = Date()
        let inputs: [CullInput] = (0..<500).map { i in
            let closed = i % 10 == 0
            let m = PhotoQualityMetrics(
                sharpnessScore: closed ? 0.8 : 0.7 + Double(i % 5) * 0.05,
                faceCount: 1,
                eyesOpenScore: closed ? 0.1 : 0.95,
                smileScore: 0.8,
                exposureScore: 0.85,
                framingScore: 0.75,
                featureVector: [1, 0, 0, 0]
            )
            return CullInput(id: "p-\(i)", captureDate: now.addingTimeInterval(Double(i) * 10), metrics: m)
        }
        let t0 = CFAbsoluteTimeGetCurrent()
        let ranked = CullScorer.rank(inputs)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000
        XCTAssertEqual(ranked.count, 500)
        XCTAssertLessThan(elapsedMs, 50.0)
        let closedItem = ranked.first { $0.id == "p-0" }
        XCTAssertEqual(closedItem?.decision, .reject)
        XCTAssertEqual(closedItem?.defectReason, "Eyes closed")
    }

    func testBurstGrouperSelectsBestWinner() {
        let t = Date()
        let a = CullInput(id: "b1", captureDate: t, metrics: PhotoQualityMetrics(sharpnessScore: 0.65, featureVector: [1, 0, 0]))
        let b = CullInput(id: "b2", captureDate: t.addingTimeInterval(0.5), metrics: PhotoQualityMetrics(sharpnessScore: 0.92, featureVector: [0.99, 0.05, 0]))
        let ranked = CullScorer.rank([a, b])
        XCTAssertEqual(ranked.first?.id, "b2")
        XCTAssertTrue(ranked.first?.isBurstWinner == true)
        XCTAssertEqual(ranked.first?.decision, .keep)
        XCTAssertEqual(ranked.last?.decision, .maybe)
    }

    func testAIAutoDevelopBacklitAndDeSmartphone() {
        let stats = SceneStats(category: .backlit, meanLuminance: 0.25, shadowClippedRatio: 0.08, hasFaces: true)
        let r = AIAutoDevelopSolver.solve(stats: stats, naturalCamera: true, strength: 1.0)
        XCTAssertGreaterThan(r.tone.exposure, 0.2)
        XCTAssertGreaterThanOrEqual(r.tone.shadows, 0.4)
        XCTAssertEqual(r.presence, PresenceSettings())
        XCTAssertTrue(r.masks.isEmpty)
        XCTAssertEqual(r.filmGrain, FilmGrainSettings())
        XCTAssertEqual(r.detail, DetailSettings())
        XCTAssertEqual(AIAutoDevelopSolver.solve(stats: stats, naturalCamera: true, strength: 0), .identity)
    }

    func testAIAutoDevelopProtectsDarkDetailsWhenShadowsAreHeavy() {
        let stats = SceneStats(
            category: .portrait,
            meanLuminance: 0.36,
            highlightClippedRatio: 0.01,
            shadowClippedRatio: 0.08,
            dynamicRange: 0.80,
            hasFaces: true,
            darkToneRatio: 0.35,
            p05Luminance: 0.0,
            p95Luminance: 0.83
        )
        let r = AIAutoDevelopSolver.solve(stats: stats, naturalCamera: true, strength: 1.0)
        XCTAssertGreaterThan(r.tone.blacks, 0)
        XCTAssertGreaterThanOrEqual(r.tone.shadows, 0.28)
        XCTAssertEqual(r.toneCurve, ToneCurveSettings())
    }

    func testAIAutoDevelopAddsDynamicPunchAndAnchorsBlacks() {
        let stats = SceneStats(
            category: .portrait,
            meanLuminance: 0.39,
            highlightClippedRatio: 0.01,
            shadowClippedRatio: 0.01,
            dynamicRange: 0.79,
            hasFaces: true,
            darkToneRatio: 0.30,
            p05Luminance: 0.04,
            p95Luminance: 0.85,
            brightToneRatio: 0.24
        )
        let r = AIAutoDevelopSolver.solve(stats: stats, naturalCamera: true, strength: 1.0)
        XCTAssertGreaterThanOrEqual(r.tone.contrast, 0.18)
        XCTAssertGreaterThanOrEqual(r.tone.shadows, 0.18)
        XCTAssertLessThan(r.tone.blacks, 0)
        XCTAssertLessThanOrEqual(r.tone.highlights, -0.22)
        XCTAssertLessThanOrEqual(r.tone.whites, 0.08)
        XCTAssertEqual(r.hsl, HSLSettings())
        XCTAssertEqual(r.presence, PresenceSettings())
        XCTAssertEqual(r.toneCurve, ToneCurveSettings())
    }

    func testToneMatchSolverNormalAndMixedLightingWarning() {
        let ref = OKLabStats(meanL: 0.65, meanA: 0.05, meanB: 0.08, sampleCount: 200)
        let warmTarget = OKLabStats(meanL: 0.55, meanA: 0.02, meanB: 0.02, sampleCount: 200)
        let ok = ToneMatchSolver.solve(reference: ref, target: warmTarget, anchor: .skinTones, strength: 1.0)
        XCTAssertEqual(ok.warning, .none)
        XCTAssertGreaterThan(ok.recipe.wb.temp, 5500)
        XCTAssertGreaterThan(ok.recipe.tone.exposure, 0)

        let neonOutlier = OKLabStats(meanL: 0.20, meanA: 0.25, meanB: -0.25, sampleCount: 150)
        let warned = ToneMatchSolver.solve(reference: ref, target: neonOutlier)
        XCTAssertEqual(warned.warning, .mixedLighting)

        let empty = ToneMatchSolver.solve(reference: ref, target: OKLabStats(meanL: 0.5, meanA: 0, meanB: 0, sampleCount: 0))
        XCTAssertEqual(empty.warning, .missingTargetSamples)
    }

    func testStyleApplierNormalizeAndProtectSkinTones() {
        let darkStats = OKLabStats(meanL: 0.30, meanA: 0, meanB: 0, sampleCount: 100)
        let styledProtected = StyleApplier.apply(style: CuratedLooks.vintageWarmFilm, normalizedStats: darkStats, intensity: 1.0, protectSkinTones: true)
        let styledRaw = StyleApplier.apply(style: CuratedLooks.vintageWarmFilm, normalizedStats: darkStats, intensity: 1.0, protectSkinTones: false)
        XCTAssertGreaterThan(styledProtected.tone.exposure, 0)
        XCTAssertGreaterThan(styledProtected.filmGrain.amount, 0)
        XCTAssertLessThan(styledProtected.colorGrading.highlights.saturation, styledRaw.colorGrading.highlights.saturation)
    }

    func testSmartCropZeroFaceClippingAndInscribedRotation() {
        let faces = [
            NormalizedBox(x: 0.34, y: 0.18, width: 0.12, height: 0.20),
            NormalizedBox(x: 0.50, y: 0.20, width: 0.12, height: 0.20)
        ]
        let anchors = CropAnchors(subjectBox: nil, faceBoxes: faces, horizonAngleDegrees: 4.0)
        let geo = SmartCropSolver.solve(anchors: anchors, imageAspect: 16.0 / 9.0, targetAspect: 4.0 / 5.0, rule: .portraitHeadroom)
        let safe = SmartCropSolver.inscribedBounds(angleDegrees: 4.0)
        XCTAssertGreaterThanOrEqual(geo.cropRect.x, safe.minX - 1e-6)
        XCTAssertGreaterThanOrEqual(geo.cropRect.y, safe.minY - 1e-6)
        XCTAssertLessThanOrEqual(geo.cropRect.x + geo.cropRect.width, safe.maxX + 1e-6)
        XCTAssertLessThanOrEqual(geo.cropRect.y + geo.cropRect.height, safe.maxY + 1e-6)
        for f in faces {
            XCTAssertLessThanOrEqual(geo.cropRect.x, f.minX + 0.001)
            XCTAssertGreaterThanOrEqual(geo.cropRect.x + geo.cropRect.width, f.maxX - 0.001)
        }
    }

    func testPrintMathA4AndA3Readiness() {
        let fullA3 = PrintMath.evaluate(croppedSize: PixelSize(width: 3600, height: 5000), target: .a3)
        XCTAssertEqual(fullA3.status, .ready)
        XCTAssertEqual(fullA3.recommendedUpscale, .x1)

        let cropA3 = PrintMath.evaluate(croppedSize: PixelSize(width: 1800, height: 2600), target: .a3)
        XCTAssertEqual(cropA3.status, .recommend2x)
        XCTAssertEqual(cropA3.recommendedUpscale, .x2)

        let tightA3 = PrintMath.evaluate(croppedSize: PixelSize(width: 1000, height: 1400), target: .a3)
        XCTAssertEqual(tightA3.status, .recommend4x)
        XCTAssertEqual(tightA3.recommendedUpscale, .x4)
    }

    func testWhiteBalanceSamplerAndBlackGuard() {
        let base = WhiteBalanceSettings(temp: 5500, tint: 0)
        let warmSample = WhiteBalanceSampler.solveTempTint(r: 0.85, g: 0.50, b: 0.35, current: base)
        XCTAssertLessThan(warmSample.temp, base.temp)

        let coolSample = WhiteBalanceSampler.solveTempTint(r: 0.35, g: 0.50, b: 0.85, current: base)
        XCTAssertGreaterThan(coolSample.temp, base.temp)

        let greenSample = WhiteBalanceSampler.solveTempTint(r: 0.40, g: 0.80, b: 0.40, current: base)
        XCTAssertLessThan(greenSample.tint, 0)

        let blackGuard = WhiteBalanceSampler.solveTempTint(r: 0.0, g: 0.01, b: 0.0, current: base)
        XCTAssertEqual(blackGuard, base)
    }

    func testCanvasViewportMathZoomPanAndCropResize() {
        XCTAssertEqual(CanvasViewportMath.clampZoom(0.01), 0.0625)
        XCTAssertEqual(CanvasViewportMath.clampZoom(12.0), 8.0)

        let pan = CanvasViewportMath.clampPan(
            offset: CGSize(width: 500, height: -500),
            imageSize: CGSize(width: 1000, height: 800),
            viewSize: CGSize(width: 600, height: 600),
            scale: 1.0,
            backingScale: 1.0
        )
        XCTAssertEqual(pan.width, 200, accuracy: 0.01)
        XCTAssertEqual(pan.height, -100, accuracy: 0.01)

        let retinaPan = CanvasViewportMath.clampPan(
            offset: CGSize(width: 500, height: -500),
            imageSize: CGSize(width: 1600, height: 1200),
            viewSize: CGSize(width: 600, height: 500),
            scale: 1.0,
            backingScale: 2.0
        )
        XCTAssertEqual(retinaPan.width, 100, accuracy: 0.01)
        XCTAssertEqual(retinaPan.height, -50, accuracy: 0.01)

        let rect = CropRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6)
        let moved = CanvasViewportMath.resizedCrop(rect, handle: .move, deltaX: 0.5, deltaY: -0.5, lockedAspect: nil, imageAspect: 1.5)
        XCTAssertEqual(moved.x, 0.4, accuracy: 0.001)
        XCTAssertEqual(moved.y, 0.0, accuracy: 0.001)

        let locked = CanvasViewportMath.resizedCrop(rect, handle: .bottomRight, deltaX: -0.1, deltaY: 0.0, lockedAspect: 1.0, imageAspect: 1.5)
        XCTAssertEqual((locked.width * 1.5) / locked.height, 1.0, accuracy: 0.02)
    }

    func testGeometrySettingsBackwardCompatibleDecode() throws {
        let legacyJSON = #"{"cropRect":{"x":0.1,"y":0.1,"width":0.8,"height":0.8},"straightenAngle":2.5,"aspectRatioPreset":"4:5"}"#
        let decoded = try JSONDecoder().decode(GeometrySettings.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.straightenAngle, 2.5)
        XCTAssertEqual(decoded.rotation90, 0)
        XCTAssertFalse(decoded.flipHorizontal)
        XCTAssertEqual(decoded.verticalPerspective, 0)
    }

    func testSplineCurveEvaluatorMonotonicityUpsertAndRemove() {
        let linear = SplineCurveEvaluator.evaluateLUT(points: ToneCurveSettings.linearPoints, samples: 11)
        XCTAssertEqual(linear[0], 0.0, accuracy: 1e-6)
        XCTAssertEqual(linear[5], 0.5, accuracy: 1e-6)
        XCTAssertEqual(linear[10], 1.0, accuracy: 1e-6)

        var pts = ToneCurveSettings.linearPoints
        pts = SplineCurveEvaluator.upsertPoint(CurvePoint(x: 0.25, y: 0.15), in: pts)
        pts = SplineCurveEvaluator.upsertPoint(CurvePoint(x: 0.75, y: 0.85), in: pts)
        XCTAssertEqual(pts.count, 4)

        let lut = SplineCurveEvaluator.evaluateLUT(points: pts, samples: 65)
        for i in 1..<lut.count {
            XCTAssertGreaterThanOrEqual(lut[i], lut[i - 1] - 1e-6)
        }
        XCTAssertGreaterThan(SplineCurveEvaluator.evaluate(x: 0.75, points: pts), 0.80)

        let cannotRemoveEndpoint = SplineCurveEvaluator.removePoint(at: 0, from: pts)
        XCTAssertEqual(cannotRemoveEndpoint.count, 4)
        let removedInterior = SplineCurveEvaluator.removePoint(at: 1, from: pts)
        XCTAssertEqual(removedInterior.count, 3)
    }

    func testLocalMaskBackwardCompatibleDecodeAndBrushStrokeRoundTrip() throws {
        let legacyMaskJSON = #"{"kind":"radialGradient","name":"Old Radial","inverted":false,"opacity":0.8,"exposure":0.5,"contrast":0.1,"saturation":0.0,"warmth":0.0,"centerX":0.5,"centerY":0.5,"radiusX":0.3,"radiusY":0.3}"#
        let decoded = try JSONDecoder().decode(LocalMask.self, from: Data(legacyMaskJSON.utf8))
        XCTAssertEqual(decoded.name, "Old Radial")
        XCTAssertEqual(decoded.temp, 0)
        XCTAssertEqual(decoded.feather, 0.5)
        XCTAssertTrue(decoded.brushStrokes.isEmpty)

        var brush = LocalMask(kind: .brush, name: "Brush", exposure: 0.7)
        brush.brushStrokes = [MaskBrushStroke(points: [CurvePoint(x: 0.2, y: 0.2), CurvePoint(x: 0.8, y: 0.8)], radius: 0.08, feather: 0.4, erase: false)]
        let data = try JSONEncoder().encode(brush)
        let roundTrip = try JSONDecoder().decode(LocalMask.self, from: data)
        XCTAssertEqual(roundTrip.brushStrokes.count, 1)
        XCTAssertEqual(roundTrip.brushStrokes[0].points.count, 2)
    }

    func testUserPresetStoreRoundTripAndRecipeSyncBlend() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("darklab-preset-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = UserPresetStore(directoryURL: tmp)
        XCTAssertFalse(UserPresetStore.builtInPresets.isEmpty)

        var r = EditRecipe.identity
        r.tone.exposure = 1.0
        r.hsl.orange.saturation = 0.6
        r.colorGrading.shadows = ColorWheel(hue: 200, saturation: 0.4, luminance: 0.2)
        let custom = UserPreset(name: "Test Preset", recipe: r)
        try store.saveUserPresets(UserPresetStore.builtInPresets + [custom])

        let loaded = store.loadUserPresets()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].name, "Test Preset")

        let half = RecipeSync.blend(from: .identity, to: r, amount: 0.5)
        XCTAssertEqual(half.tone.exposure, 0.5, accuracy: 0.001)
        XCTAssertEqual(half.hsl.orange.saturation, 0.3, accuracy: 0.001)
        XCTAssertEqual(half.colorGrading.shadows.saturation, 0.2, accuracy: 0.001)
    }

    func testPortraitDepthBackwardCompatibleDecode() throws {
        let legacyJSON = #"{"version":"2.0"}"#
        let decoded = try JSONDecoder().decode(EditRecipe.self, from: Data(legacyJSON.utf8))
        XCTAssertFalse(decoded.portraitDepth.isEnabled)
        XCTAssertEqual(decoded.portraitDepth.aperture, 2.8, accuracy: 0.001)
    }

    func testColorWheelMathClockwiseMatchesAngularGradient() {
        let red = ColorWheelMath.hueSaturation(dx: 50, dy: 0, maxRadius: 50)
        XCTAssertEqual(red.hue, 0, accuracy: 0.5)
        XCTAssertEqual(red.saturation, 1.0, accuracy: 0.01)

        let yellow = ColorWheelMath.hueSaturation(dx: 25, dy: 43.3, maxRadius: 50)
        XCTAssertEqual(yellow.hue, 60, accuracy: 1.0)

        let green = ColorWheelMath.hueSaturation(dx: -25, dy: 43.3, maxRadius: 50)
        XCTAssertEqual(green.hue, 120, accuracy: 1.0)

        let blue = ColorWheelMath.hueSaturation(dx: -25, dy: -43.3, maxRadius: 50)
        XCTAssertEqual(blue.hue, 240, accuracy: 1.0)

        let magenta = ColorWheelMath.hueSaturation(dx: 25, dy: -43.3, maxRadius: 50)
        XCTAssertEqual(magenta.hue, 300, accuracy: 1.0)

        let off = ColorWheelMath.puckOffset(hue: 60, saturation: 1.0, maxRadius: 50)
        XCTAssertGreaterThan(off.dx, 0)
        XCTAssertGreaterThan(off.dy, 0)
    }

    func testAssetEditDocumentRoundTripLegacyFallbackAndByteTrimming() throws {
        var r1 = EditRecipe.identity
        r1.tone.exposure = 0.5
        var r2 = r1
        r2.wb.temp = 6400
        var stack = EditHistoryStack(initial: .identity, label: "Original")
        stack.push(r1, label: "Exposure")
        stack.push(r2, label: "WB Temp")
        let snap = EditSnapshot(name: "Warm Look", recipe: r2)
        let doc = AssetEditDocument(recipe: r2, history: stack, snapshots: [snap])

        let encoded = try RecipeCodec.encodeDocument(doc)
        let decoded = try RecipeCodec.decodeDocument(encoded)
        XCTAssertEqual(decoded.recipe, r2)
        XCTAssertEqual(decoded.history.entries.map(\.label), ["Original", "Exposure", "WB Temp"])
        XCTAssertEqual(decoded.snapshots.count, 1)
        XCTAssertEqual(try RecipeCodec.decode(encoded), r2)

        let legacyData = try RecipeCodec.encode(r2)
        let wrapped = try RecipeCodec.decodeDocument(legacyData)
        XCTAssertEqual(wrapped.recipe, r2)
        XCTAssertEqual(wrapped.history.entries.map(\.label), ["Original", "Saved Edits"])

        var bigStack = EditHistoryStack(initial: .identity, label: "Original")
        for i in 1...40 {
            var r = EditRecipe.identity
            r.tone.exposure = Double(i) * 0.05
            bigStack.push(r, label: "Step \(i)")
        }
        let bigDoc = AssetEditDocument(recipe: bigStack.current, history: bigStack)
        let trimmed = bigDoc.trimmedForAdjustmentData(maxBytes: 4000)
        XCTAssertLessThan(trimmed.history.entries.count, bigStack.entries.count)
        XCTAssertEqual(trimmed.history.entries.first?.label, "Original")
        XCTAssertEqual(trimmed.history.current, bigStack.current)
    }

    func testAIAutoDevelopEvaluatesOriginalAndPreservesNonAIParameters() {
        var base = EditRecipe.identity
        base.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        base.geometry.rotation90 = 90
        base.geometry.straightenAngle = 3.5
        base.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.0)
        base.presence = PresenceSettings(texture: 0.22, clarity: 0.31, dehaze: 0.14, vibrance: -0.18, saturation: 0.12)
        base.toneCurve = ToneCurveSettings(
            shadowsLift: 0.08,
            darks: -0.12,
            lights: 0.15,
            highlightsLift: -0.05,
            rgbPoints: [CurvePoint(x: 0, y: 0), CurvePoint(x: 0.25, y: 0.18), CurvePoint(x: 0.75, y: 0.84), CurvePoint(x: 1, y: 1)]
        )
        base.hsl.orange.luminance = 0.15
        base.colorGrading.shadows = ColorWheel(hue: 210, saturation: 0.4, luminance: -0.05)
        base.filmGrain = FilmGrainPreset.triX400.settings
        base.masks = [LocalMask(kind: .sky, name: "Sky", exposure: -0.35)]
        base.detail = DetailSettings(sharpening: 0.4, luminanceNR: 0.1, colorNR: 0.1, deSmartphoneHalo: 0.2)
        base.vignette = VignetteSettings(amount: -0.3, midpoint: 0.45, feather: 0.6)
        base.printIntent = PrintIntentSettings(upscaleFactor: .x2, deSmartphone: true, media: .glossy, colorProfile: .adobeRGB)
        base.appliedPreset = AppliedPresetState(
            presetId: UUID(),
            presetName: "Test",
            amount: 0.8,
            base: PresetLayerValues(),
            target: PresetLayerValues()
        )
        base.enabledSections.presence = false
        base.enabledSections.toneCurve = false
        base.wb = WhiteBalanceSettings(temp: 7900, tint: 28)
        base.tone.exposure = 1.75

        let stats = SceneStats(
            category: .portrait,
            meanLuminance: 0.32,
            highlightClippedRatio: 0.01,
            shadowClippedRatio: 0.07,
            dynamicRange: 0.58,
            saturationMean: 0.30,
            warmthBias: 0.22,
            hasFaces: true,
            darkToneRatio: 0.30,
            p05Luminance: 0.02,
            p95Luminance: 0.80,
            brightToneRatio: 0.10
        )

        let fromIdentity = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: .identity, naturalCamera: true, strength: 1.0)
        let first = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: base, naturalCamera: true, strength: 1.0)
        let second = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: first, naturalCamera: true, strength: 1.0)

        XCTAssertEqual(first.wb, fromIdentity.wb)
        XCTAssertEqual(first.tone, fromIdentity.tone)
        XCTAssertEqual(second, first)

        let partial1 = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: base, naturalCamera: true, strength: 0.7)
        let partial2 = AIAutoDevelopSolver.solve(stats: stats, baseRecipe: partial1, naturalCamera: true, strength: 0.7)
        XCTAssertEqual(partial1, partial2)
        XCTAssertEqual(AIAutoDevelopSolver.solve(stats: stats, baseRecipe: base, naturalCamera: true, strength: 0.0), base)

        XCTAssertEqual(first.geometry, base.geometry)
        XCTAssertEqual(first.portraitDepth, base.portraitDepth)
        XCTAssertEqual(first.presence, base.presence)
        XCTAssertEqual(first.toneCurve, base.toneCurve)
        XCTAssertEqual(first.hsl, base.hsl)
        XCTAssertEqual(first.colorGrading, base.colorGrading)
        XCTAssertEqual(first.filmGrain, base.filmGrain)
        XCTAssertEqual(first.masks, base.masks)
        XCTAssertEqual(first.detail, base.detail)
        XCTAssertEqual(first.vignette, base.vignette)
        XCTAssertEqual(first.printIntent, base.printIntent)
        XCTAssertEqual(first.appliedPreset, base.appliedPreset)
        XCTAssertEqual(first.enabledSections, base.enabledSections)

        let wbOnly = AIAutoDevelopSolver.solveWhiteBalance(stats: stats, baseRecipe: base)
        XCTAssertEqual(wbOnly.wb, fromIdentity.wb)
        XCTAssertEqual(wbOnly.wb.tint, 0)
        XCTAssertEqual(wbOnly.tone, base.tone)
        XCTAssertEqual(wbOnly.geometry, base.geometry)
        XCTAssertEqual(wbOnly.presence, base.presence)
        XCTAssertEqual(wbOnly.toneCurve, base.toneCurve)

        let toneOnly = AIAutoDevelopSolver.solveBasicTone(stats: stats, baseRecipe: base)
        XCTAssertEqual(toneOnly.tone, fromIdentity.tone)
        XCTAssertEqual(toneOnly.wb, base.wb)
        XCTAssertEqual(toneOnly.geometry, base.geometry)
        XCTAssertEqual(toneOnly.presence, base.presence)
        XCTAssertEqual(toneOnly.toneCurve, base.toneCurve)
    }

    func testStyleApplierComposesIncrementallyOntoBasePhase() {
        var base = EditRecipe.identity
        base.geometry.rotation90 = 180
        base.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.2)
        base.masks = [LocalMask(kind: .subject, name: "Subject", exposure: 0.2)]
        base.tone.exposure = 0.35
        base.tone.contrast = 0.10
        base.presence.vibrance = 0.12

        let styled = StyleApplier.apply(style: CuratedLooks.vintageWarmFilm, to: base, intensity: 1.0, protectSkinTones: true)
        XCTAssertEqual(styled.geometry, base.geometry)
        XCTAssertEqual(styled.portraitDepth, base.portraitDepth)
        XCTAssertEqual(styled.masks, base.masks)
        XCTAssertEqual(styled.tone.exposure, 0.35, accuracy: 0.001)
        XCTAssertGreaterThan(styled.tone.contrast, base.tone.contrast)
        XCTAssertGreaterThan(styled.presence.vibrance, base.presence.vibrance)
    }

    func testSmartCropPreservesPriorOrientationAndPerspective() {
        var prior = GeometrySettings()
        prior.rotation90 = 90
        prior.flipHorizontal = true
        prior.verticalPerspective = 0.25
        let anchors = CropAnchors(subjectBox: NormalizedBox(x: 0.2, y: 0.2, width: 0.6, height: 0.6), faceBoxes: [], horizonAngleDegrees: 2.0)
        let solved = SmartCropSolver.solve(anchors: anchors, imageAspect: 1.5, targetAspect: 1.0, preserving: prior)
        XCTAssertEqual(solved.rotation90, 90)
        XCTAssertTrue(solved.flipHorizontal)
        XCTAssertEqual(solved.verticalPerspective, 0.25, accuracy: 0.001)
        XCTAssertEqual(solved.aspectRatioPreset, .ratio1x1)
    }

    func testApplyPresetPreservesGeometryMasksAndUntouchedTone() {
        var base = EditRecipe.identity
        base.geometry.cropRect = CropRect(x: 0.15, y: 0.15, width: 0.7, height: 0.7)
        base.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 1.8)
        base.masks = [LocalMask(kind: .sky, name: "Sky", exposure: -0.3)]
        base.tone.exposure = 0.6

        var preset = EditRecipe.identity
        preset.tone.contrast = 0.22
        preset.filmGrain = FilmGrainPreset.portra400Fine.settings

        let applied = RecipeSync.applyPreset(preset, onto: base)
        XCTAssertEqual(applied.geometry, base.geometry)
        XCTAssertEqual(applied.portraitDepth, base.portraitDepth)
        XCTAssertEqual(applied.masks, base.masks)
        XCTAssertEqual(applied.tone.exposure, 0.6, accuracy: 0.001)
        XCTAssertEqual(applied.tone.contrast, 0.22, accuracy: 0.001)
        XCTAssertEqual(applied.filmGrain, preset.filmGrain)
    }

    func testHistoryEntryActionMetadataRoundTripAndLegacyDecode() throws {
        var r = EditRecipe.identity
        r.tone.exposure = 0.4
        var stack = EditHistoryStack(initial: .identity, label: "Original")
        stack.push(r, label: "Exposure", detail: "+0.40", actionKind: .tone)
        let doc = AssetEditDocument(recipe: r, history: stack)
        let data = try RecipeCodec.encodeDocument(doc)
        let decoded = try RecipeCodec.decodeDocument(data)
        XCTAssertEqual(decoded.history.entries.first?.actionKind, .original)
        XCTAssertEqual(decoded.history.entries.last?.actionKind, .tone)
        XCTAssertEqual(decoded.history.entries.last?.detail, "+0.40")

        let legacyEntryJSON = Data(#"{"label":"WB Temp","recipe":{"version":"2.0"}}"#.utf8)
        let legacyEntry = try JSONDecoder().decode(HistoryEntry.self, from: legacyEntryJSON)
        XCTAssertNil(legacyEntry.detail)
        XCTAssertEqual(legacyEntry.actionKind, .adjustment)
    }

    func testSectionTogglesBackwardCompatibleDecodeAndAllSectionsToggle() throws {
        let legacyJSON = Data(#"{"version":"2.0"}"#.utf8)
        let decoded = try JSONDecoder().decode(EditRecipe.self, from: legacyJSON)
        for section in DevelopSection.allCases {
            if section == .portraitDepth {
                XCTAssertFalse(decoded.isSectionEnabled(section))
            } else {
                XCTAssertTrue(decoded.isSectionEnabled(section))
            }
        }

        var r = decoded
        for section in DevelopSection.allCases {
            r.setSectionEnabled(section, false)
            XCTAssertFalse(r.isSectionEnabled(section))
            r.setSectionEnabled(section, true)
            XCTAssertTrue(r.isSectionEnabled(section))
        }
        let roundTrip = try RecipeCodec.decode(try RecipeCodec.encode(r))
        XCTAssertEqual(roundTrip, r)
    }

    func testAppliedPresetToggleOffRestoresBaseAndOnRestoresBlendedAmount() {
        var base = EditRecipe.identity
        base.geometry.rotation90 = 90
        base.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.0)
        base.masks = [LocalMask(kind: .sky, name: "Sky", exposure: -0.4)]
        base.tone.exposure = 0.25

        var target = base
        target.tone.exposure = 0.85
        target.tone.contrast = 0.30
        target.wb.temp = 6600
        target.filmGrain = FilmGrainPreset.portra400Fine.settings

        target.appliedPreset = AppliedPresetState(
            presetId: UUID(),
            presetName: "Warm",
            amount: 0.5,
            base: PresetLayerValues(from: base),
            target: PresetLayerValues(from: target)
        )
        target.setSectionEnabled(.presets, true)
        XCTAssertEqual(target.tone.exposure, 0.55, accuracy: 0.001)
        XCTAssertEqual(target.wb.temp, 6050, accuracy: 0.1)

        target.setSectionEnabled(.presets, false)
        XCTAssertEqual(target.tone.exposure, 0.25, accuracy: 0.001)
        XCTAssertEqual(target.tone.contrast, 0.0, accuracy: 0.001)
        XCTAssertEqual(target.wb.temp, 5500, accuracy: 0.1)
        XCTAssertEqual(target.geometry, base.geometry)
        XCTAssertEqual(target.portraitDepth, base.portraitDepth)
        XCTAssertEqual(target.masks, base.masks)

        target.setSectionEnabled(.presets, true)
        XCTAssertEqual(target.tone.exposure, 0.55, accuracy: 0.001)
        XCTAssertEqual(target.wb.temp, 6050, accuracy: 0.1)
    }

    func testCanvasViewportMathPixelDrawableSizeAndAspectPreservingRenderTransform() {
        XCTAssertEqual(CanvasViewportMath.pixelDrawableSize(viewSize: .zero, backingScale: 2.0), .zero)
        XCTAssertEqual(
            CanvasViewportMath.pixelDrawableSize(viewSize: CGSize(width: 640.3, height: 480.7), backingScale: 2.0),
            CGSize(width: 1281, height: 961)
        )

        let imageExtent = CGRect(x: 0, y: 0, width: 1600, height: 1200)
        let expectedAspect = imageExtent.width / imageExtent.height
        let cases: [(CGSize, CGSize, Bool, Double)] = [
            (CGSize(width: 1200, height: 500), CGSize(width: 2400, height: 1000), true, 1.0),
            (CGSize(width: 700, height: 700), CGSize(width: 1400, height: 1400), true, 1.0),
            (CGSize(width: 400, height: 900), CGSize(width: 800, height: 1800), true, 1.0),
            (CGSize(width: 900, height: 500), CGSize(width: 1000, height: 1000), true, 1.0),
            (CGSize(width: 800, height: 600), CGSize(width: 1600, height: 1200), false, 1.5)
        ]
        for (viewSize, drawableSize, fit, zoom) in cases {
            let xform = CanvasViewportMath.renderTransform(
                imageExtent: imageExtent,
                drawableSize: drawableSize,
                viewSize: viewSize,
                isFitToWindow: fit,
                zoomScale: zoom,
                panOffset: CGSize(width: 20, height: -15)
            )
            let texRect = imageExtent.applying(xform)
            let screenRect = CGRect(
                x: texRect.minX * (viewSize.width / drawableSize.width),
                y: viewSize.height - texRect.maxY * (viewSize.height / drawableSize.height),
                width: texRect.width * (viewSize.width / drawableSize.width),
                height: texRect.height * (viewSize.height / drawableSize.height)
            )
            let expectedRect = CanvasViewportMath.displayedImageRect(
                imageSize: imageExtent.size,
                viewSize: viewSize,
                isFitToWindow: fit,
                zoomScale: zoom,
                panOffset: CGSize(width: 20, height: -15),
                backingScale: drawableSize.width / viewSize.width
            )
            XCTAssertEqual(screenRect.width / screenRect.height, expectedAspect, accuracy: 1e-4)
            XCTAssertEqual(screenRect.minX, expectedRect.minX, accuracy: 1e-3)
            XCTAssertEqual(screenRect.minY, expectedRect.minY, accuracy: 1e-3)
            XCTAssertEqual(screenRect.width, expectedRect.width, accuracy: 1e-3)
            XCTAssertEqual(screenRect.height, expectedRect.height, accuracy: 1e-3)
        }
    }

    func testSelectivePastePreservesSectionToggleFlags() {
        var src = EditRecipe.identity
        src.wb.temp = 6800
        src.enabledSections.whiteBalance = false
        src.tone.exposure = 0.8
        src.enabledSections.tone = false

        let dst = EditRecipe.identity
        let pasted = RecipeSync.apply(groups: [.whiteBalance], from: src, to: dst)
        XCTAssertFalse(pasted.enabledSections.whiteBalance)
        XCTAssertTrue(pasted.enabledSections.tone)
    }

    func testBuiltInFilmGrainPresetsHaveCalibratedMonotonicAmounts() {
        let presets = FilmGrainPreset.builtIn
        XCTAssertEqual(presets.count, 4)
        for preset in presets {
            XCTAssertGreaterThanOrEqual(preset.settings.amount, 0.20)
            XCTAssertLessThanOrEqual(preset.settings.amount, 0.75)
        }
        XCTAssertLessThan(FilmGrainPreset.naturalSensor.settings.amount, FilmGrainPreset.portra400Fine.settings.amount)
        XCTAssertLessThan(FilmGrainPreset.portra400Fine.settings.amount, FilmGrainPreset.cinestill800T.settings.amount)
        XCTAssertLessThan(FilmGrainPreset.cinestill800T.settings.amount, FilmGrainPreset.triX400.settings.amount)
        XCTAssertEqual(FilmGrainPreset.triX400.settings.chromaticity, 0.0, accuracy: 1e-6)
        XCTAssertGreaterThan(FilmGrainPreset.naturalSensor.settings.chromaticity, 0.0)
        XCTAssertGreaterThan(FilmGrainPreset.portra400Fine.settings.chromaticity, 0.0)
        XCTAssertGreaterThan(FilmGrainPreset.cinestill800T.settings.chromaticity, 0.0)
    }

    func testStraightenMathAndIndependentRecipeSync() {
        XCTAssertNil(StraightenMath.referenceLineDeltaDegrees(from: .zero, to: CGPoint(x: 4, y: 3)))

        let hUpRight = StraightenMath.referenceLineDeltaDegrees(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 100, y: 90))!
        let hUpRightRev = StraightenMath.referenceLineDeltaDegrees(from: CGPoint(x: 100, y: 90), to: CGPoint(x: 0, y: 100))!
        XCTAssertEqual(hUpRight, 5.7106, accuracy: 0.01)
        XCTAssertEqual(hUpRight, hUpRightRev, accuracy: 1e-6)

        let hDownRight = StraightenMath.referenceLineDeltaDegrees(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 100, y: 110))!
        XCTAssertEqual(hDownRight, -5.7106, accuracy: 0.01)

        let vLeanRight = StraightenMath.referenceLineDeltaDegrees(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 110, y: 0))!
        let vLeanRightRev = StraightenMath.referenceLineDeltaDegrees(from: CGPoint(x: 110, y: 0), to: CGPoint(x: 100, y: 100))!
        XCTAssertEqual(vLeanRight, -5.7106, accuracy: 0.01)
        XCTAssertEqual(vLeanRight, vLeanRightRev, accuracy: 1e-6)

        XCTAssertEqual(StraightenMath.combinedAngle(current: 42.0, delta: 10.0), 45.0, accuracy: 1e-6)
        XCTAssertEqual(StraightenMath.combinedAngle(current: -42.0, delta: -10.0), -45.0, accuracy: 1e-6)
        XCTAssertGreaterThan(StraightenMath.inscribedScale(angleDegrees: 10.0, aspect: 1.5), 1.0)
        XCTAssertEqual(StraightenMath.inscribedScale(angleDegrees: 0.0, aspect: 1.5), 1.0, accuracy: 1e-6)

        var src = EditRecipe.identity
        src.geometry.straightenAngle = 4.5
        src.enabledSections.straighten = false
        src.geometry.cropRect = CropRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        let dst = EditRecipe.identity
        let straightOnly = RecipeSync.apply(groups: [.straighten], from: src, to: dst)
        XCTAssertEqual(straightOnly.geometry.straightenAngle, 4.5, accuracy: 1e-6)
        XCTAssertFalse(straightOnly.enabledSections.straighten)
        XCTAssertEqual(straightOnly.geometry.cropRect, .full)

        let geoOnly = RecipeSync.apply(groups: [.geometry], from: src, to: dst)
        XCTAssertEqual(geoOnly.geometry.cropRect, src.geometry.cropRect)
        XCTAssertEqual(geoOnly.geometry.straightenAngle, 0.0, accuracy: 1e-6)

        let clamped = StraightenMath.clampPoint(
            CGPoint(x: 50, y: 500),
            to: CGRect(x: 100, y: 80, width: 400, height: 300)
        )
        XCTAssertEqual(clamped, CGPoint(x: 100, y: 380))
    }

    func testZoomParityLogicalPixelSizeAndSteps() {
        let logical = CanvasViewportMath.logicalPixelSize(
            renderedSize: CGSize(width: 1440, height: 1080),
            previewSourceSize: CGSize(width: 1440, height: 1080),
            originalSourceSize: CGSize(width: 4032, height: 3024)
        )
        XCTAssertEqual(logical.width, 4032, accuracy: 1)
        XCTAssertEqual(logical.height, 3024, accuracy: 1)

        let rect2x = CanvasViewportMath.displayedImageRect(
            imageSize: logical,
            viewSize: CGSize(width: 1200, height: 800),
            isFitToWindow: false,
            zoomScale: 1.0,
            panOffset: .zero,
            backingScale: 2.0
        )
        XCTAssertEqual(rect2x.width * 2.0, 4032, accuracy: 1)

        let rect1x = CanvasViewportMath.displayedImageRect(
            imageSize: logical,
            viewSize: CGSize(width: 1200, height: 800),
            isFitToWindow: false,
            zoomScale: 1.0,
            panOffset: .zero,
            backingScale: 1.0
        )
        XCTAssertEqual(rect1x.width, 4032, accuracy: 1)

        XCTAssertEqual(CanvasViewportMath.nextZoomStep(after: 0.5), 2.0 / 3.0, accuracy: 0.001)
        XCTAssertEqual(CanvasViewportMath.previousZoomStep(before: 1.0), 2.0 / 3.0, accuracy: 0.001)
    }

    func testHistogramCurveMathSharedNormalizationAndOverlap() {
        let empty = HistogramCurveMath.normalize(red: [], green: [], blue: [])
        XCTAssertTrue(empty.red.isEmpty)

        var r = [Int](repeating: 0, count: 256)
        var g = [Int](repeating: 0, count: 256)
        var b = [Int](repeating: 0, count: 256)
        r[0] = 5000
        r[120] = 100
        g[120] = 50
        b[120] = 25
        let curves = HistogramCurveMath.normalize(red: r, green: g, blue: b)
        XCTAssertGreaterThan(curves.red[120], curves.green[120])
        XCTAssertGreaterThan(curves.green[120], curves.blue[120])
        XCTAssertEqual(curves.overlap[120], curves.blue[120], accuracy: 1e-6)
    }

    func testLibraryGridAndDevelopFilmstripLayoutMathAndActiveEntryId() {
        XCTAssertEqual(LibraryGridLayoutMath.defaultColumnsPerRow(screenLogicalWidth: 1728), 5)
        XCTAssertEqual(LibraryGridLayoutMath.defaultColumnsPerRow(screenLogicalWidth: 1920), 5)
        XCTAssertEqual(LibraryGridLayoutMath.defaultColumnsPerRow(screenLogicalWidth: 2560), 10)
        XCTAssertEqual(LibraryGridLayoutMath.defaultColumnsPerRow(screenLogicalWidth: 5120), 10)
        XCTAssertEqual(LibraryGridLayoutMath.clampColumns(0), 2)
        XCTAssertEqual(LibraryGridLayoutMath.clampColumns(20), 12)
        XCTAssertEqual(LibraryGridLayoutMath.columns(forSliderValue: LibraryGridLayoutMath.sliderValue(forColumns: 5)), 5)
        XCTAssertEqual(LibraryGridLayoutMath.columns(forSliderValue: LibraryGridLayoutMath.sliderValue(forColumns: 10)), 10)
        XCTAssertGreaterThan(LibraryGridLayoutMath.thumbnailHeight(containerWidth: 1200, columns: 5), LibraryGridLayoutMath.thumbnailHeight(containerWidth: 1200, columns: 10))

        XCTAssertEqual(DevelopFilmstripMath.clampHeight(10), 56)
        XCTAssertEqual(DevelopFilmstripMath.clampHeight(400), 240)
        let thumb = DevelopFilmstripMath.thumbnailSize(forPanelHeight: 130)
        XCTAssertEqual(thumb.height, 112, accuracy: 0.1)
        XCTAssertEqual(thumb.width / thumb.height, 4.0 / 3.0, accuracy: 0.05)

        var stack = EditHistoryStack(initial: .identity, label: "Original")
        let id0 = stack.activeEntryId
        var r = EditRecipe.identity
        r.tone.exposure = 0.5
        stack.push(r, label: "Exposure")
        let id1 = stack.activeEntryId
        XCTAssertNotEqual(id0, id1)
        _ = stack.undo()
        XCTAssertEqual(stack.activeEntryId, id0)
        _ = stack.redo()
        XCTAssertEqual(stack.activeEntryId, id1)
    }

    func testSampledRGBClampingAndConversion() {
        let clamped = SampledRGB(red: -12, green: 128, blue: 310)
        XCTAssertEqual(clamped.red, 0)
        XCTAssertEqual(clamped.green, 128)
        XCTAssertEqual(clamped.blue, 255)
        XCTAssertEqual(clamped.tuple.0, 0)
        XCTAssertEqual(clamped.tuple.1, 128)
        XCTAssertEqual(clamped.tuple.2, 255)

        let unit = SampledRGB.fromUnit(r: -0.2, g: 0.5, b: 1.4)
        XCTAssertEqual(unit, SampledRGB(red: 0, green: 128, blue: 255))
    }

    func testFloatingHistogramWindowMathDefaultAndClamping() {
        let canvas = CGRect(x: 100, y: 80, width: 1000, height: 700)
        let def = FloatingHistogramWindowMath.defaultOrigin(inCanvasScreenFrame: canvas)
        XCTAssertEqual(def.x, 114, accuracy: 0.01)
        XCTAssertEqual(def.y, 780 - 14 - 106, accuracy: 0.01)

        let primary = CGRect(x: 0, y: 0, width: 1728, height: 1080)
        let secondary = CGRect(x: 1728, y: 0, width: 2560, height: 1440)

        let negClamped = FloatingHistogramWindowMath.clampedOrigin(CGPoint(x: -50, y: -20), visibleScreenFrames: [primary])
        XCTAssertEqual(negClamped, CGPoint(x: 0, y: 0))

        let maxClamped = FloatingHistogramWindowMath.clampedOrigin(CGPoint(x: 1700, y: 1050), visibleScreenFrames: [primary])
        XCTAssertEqual(maxClamped, CGPoint(x: 1728 - 220, y: 1080 - 106))

        let onSecondary = FloatingHistogramWindowMath.clampedOrigin(CGPoint(x: 2000, y: 500), visibleScreenFrames: [primary, secondary])
        XCTAssertEqual(onSecondary, CGPoint(x: 2000, y: 500))

        let disconnectedSnap = FloatingHistogramWindowMath.clampedOrigin(CGPoint(x: 2200, y: 500), visibleScreenFrames: [primary])
        XCTAssertEqual(disconnectedSnap.x, 1728 - 220, accuracy: 0.01)

        let emptyScreens = FloatingHistogramWindowMath.clampedOrigin(CGPoint(x: 123, y: 456), visibleScreenFrames: [])
        XCTAssertEqual(emptyScreens, CGPoint(x: 123, y: 456))

        let saved = FloatingWindowOrigin(x: 420, y: 310)
        let resolvedSaved = FloatingHistogramWindowMath.resolvedOrigin(
            savedOrigin: saved,
            canvasScreenFrame: canvas,
            visibleScreenFrames: [primary]
        )
        XCTAssertEqual(resolvedSaved, CGPoint(x: 420, y: 310))

        let resolvedDefault = FloatingHistogramWindowMath.resolvedOrigin(
            savedOrigin: nil,
            canvasScreenFrame: canvas,
            visibleScreenFrames: [primary]
        )
        XCTAssertEqual(resolvedDefault, def)
    }
}
