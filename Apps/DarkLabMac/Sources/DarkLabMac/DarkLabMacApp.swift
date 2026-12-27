import AppKit
import DarkLabAI
import DarkLabCore
import DarkLabPhotos
import DarkLabRender
import DarkLabTether
import Metal
import SwiftUI

private struct NoopVerifyPhotoRepo: DarkLabPhotos.PhotoLibraryProviding {
    func authorizationState() -> PhotoPermissionState { .notDetermined }
    func requestAuthorization() async -> PhotoPermissionState { .denied }
    func fetchCollections() async -> [PhotoCollectionItem] { [] }
    func fetchAssets(in collectionId: String) async -> [PhotoAssetItem] { [] }
    func loadThumbnail(for assetId: String, targetSize: CGSize) async -> CGImage? { nil }
}

@main
struct DarkLabMacApp: App {
    @State private var vm = StudioViewModel()
    @State private var updateVM = UpdateViewModel()
    @State private var tetherVM = TetherViewModel()

    init() {
        if CommandLine.arguments.contains("--smoke-verify") {
            let dev = MTLCreateSystemDefaultDevice()?.name ?? "none"
            let demo = SampleShootGenerator.ensureDemoShoot()
            print("DARKLAB_SMOKE_OK metal=\(dev) demoCount=\(demo.count)")
            exit(0)
        }
        if CommandLine.arguments.contains("--tether-verify") {
            Self.runTetherVerify()
            exit(0)
        }
        if let idx = CommandLine.arguments.firstIndex(of: "--render-verify"),
           idx + 1 < CommandLine.arguments.count {
            Self.runRenderVerify(outDir: URL(fileURLWithPath: CommandLine.arguments[idx + 1]))
            exit(0)
        }
        if let idx = CommandLine.arguments.firstIndex(of: "--develop-verify"),
           idx + 1 < CommandLine.arguments.count {
            MainActor.assumeIsolated {
                Self.runDevelopVerify(outPath: URL(fileURLWithPath: CommandLine.arguments[idx + 1]))
            }
            exit(0)
        }
        if let idx = CommandLine.arguments.firstIndex(of: "--straighten-verify"),
           idx + 1 < CommandLine.arguments.count {
            MainActor.assumeIsolated {
                Self.runStraightenVerify(outPath: URL(fileURLWithPath: CommandLine.arguments[idx + 1]))
            }
            exit(0)
        }
        if let idx = CommandLine.arguments.firstIndex(of: "--ui-verify"),
           idx + 1 < CommandLine.arguments.count {
            MainActor.assumeIsolated {
                Self.runUIVerify(outDir: URL(fileURLWithPath: CommandLine.arguments[idx + 1]))
            }
            exit(0)
        }
    }

    @MainActor
    private static func runTetherVerify() {
        let mock = MockTetherCamera()
        mock.apply(settings: CameraSettings(exposureMode: .shutterPriority, shutterSeconds: 1.0 / 250.0, portrait: PortraitSettings(isEnabled: true, simulatedAperture: 1.8)))
        let (res, jpeg) = mock.capture(request: TetherCaptureRequest())
        guard !jpeg.isEmpty, res.format == .heif else { exit(1) }
        let studio = StudioViewModel()
        let tether = TetherViewModel()
        tether.startContinuityFallback(deviceId: "none")
        let view = TetherStudioView(studioVM: studio, tetherVM: tether)
            .frame(width: 1120, height: 760)
            .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        if let cg = renderer.cgImage {
            try? PrintExporter.export(CIImage(cgImage: cg), recipe: .identity, format: .png, to: URL(fileURLWithPath: "/tmp/tether_layout_v212.png"))
        }
        tether.stopAll()
        print("TETHER_VERIFY_OK file=\(res.filename) format=\(res.format.rawValue) bytes=\(jpeg.count)")
    }

    private static func runRenderVerify(outDir: URL) {
        let demo = SampleShootGenerator.ensureDemoShoot()
        guard let url = demo.dropFirst(2).first?.localURL,
              let ci = CIImage(contentsOf: url),
              let cg = MetalKernelLibrary.shared.ciContext.createCGImage(ci, from: ci.extent) else {
            exit(1)
        }
        let stats = SceneStatsExtractor.extract(from: cg)
        var recipe = AIAutoDevelopSolver.solve(stats: stats, naturalCamera: true, strength: 0.9)
        recipe = StyleApplier.apply(style: CuratedLooks.vintageWarmFilm, to: recipe, intensity: 0.75, protectSkinTones: true)
        let anchors = CropAnchorDetector.detect(in: cg)
        recipe.geometry = SmartCropSolver.solve(anchors: anchors, imageAspect: 1600.0 / 1200.0, targetAspect: 0.8, rule: .ruleOfThirds)
        let rendered = RenderPipeline.render(ci, recipe: recipe)
        let upscaled = TiledSuperResEngine.upscale(rendered, scale: .x2, deSmartphone: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        try? PrintExporter.export(ci, recipe: .identity, format: .png, to: outDir.appendingPathComponent("verify_before.png"))
        try? PrintExporter.export(upscaled, recipe: .identity, format: .png, to: outDir.appendingPathComponent("verify_after.png"))
        print("VISUAL_VERIFY_OK before=\(ci.extent.size) after=\(upscaled.extent.size)")
    }

    @MainActor
    private static func runDevelopVerify(outPath: URL) {
        let vm = StudioViewModel()
        let demo = SampleShootGenerator.ensureDemoShoot()
        vm.assets = demo
        vm.activeAssetId = demo.first?.id
        vm.workspaceMode = .develop
        if let url = demo.first?.localURL, let ci = CIImage(contentsOf: url) {
            vm.activeOriginalCI = ci
            vm.activePreviewCI = ci
            var r = EditRecipe.identity
            r.tone.exposure = 0.25
            r.toneCurve.rgbPoints = [CurvePoint(x: 0, y: 0), CurvePoint(x: 0.25, y: 0.2), CurvePoint(x: 0.75, y: 0.82), CurvePoint(x: 1, y: 1)]
            r.colorGrading.shadows = ColorWheel(hue: 210, saturation: 0.3, luminance: 0)
            r.portraitDepth = PortraitDepthSettings(isEnabled: true, aperture: 2.8)
            vm.recipesByAssetId[demo[0].id] = r
            vm.reRenderActive()
        }
        vm.statusBanner = "Develop Pro Ready (v2.2.0)"
        let view = StudioRootView(vm: vm, updateVM: UpdateViewModel(), tetherVM: TetherViewModel())
            .frame(width: 1280, height: 860)
            .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        guard let cg = renderer.cgImage else { exit(1) }
        try? PrintExporter.export(CIImage(cgImage: cg), recipe: .identity, format: .png, to: outPath)
        print("DEVELOP_VERIFY_OK path=\(outPath.path)")
    }

    @MainActor
    private static func runStraightenVerify(outPath: URL) {
        let vm = StudioViewModel()
        let demo = SampleShootGenerator.ensureDemoShoot()
        vm.assets = demo
        vm.activeAssetId = demo.first?.id
        vm.workspaceMode = .develop
        if let url = demo.first?.localURL, let ci = CIImage(contentsOf: url) {
            vm.activeOriginalCI = ci
            vm.activePreviewCI = ci
            var r = EditRecipe.identity
            r.geometry.straightenAngle = 4.2
            vm.recipesByAssetId[demo[0].id] = r
            vm.isStraightenMode = true
            vm.reRenderActive()
        }
        let view = StudioRootView(vm: vm, updateVM: UpdateViewModel(), tetherVM: TetherViewModel())
            .frame(width: 1280, height: 860)
            .preferredColorScheme(.dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.0
        guard let cg = renderer.cgImage else { exit(1) }
        try? PrintExporter.export(CIImage(cgImage: cg), recipe: .identity, format: .png, to: outPath)
        print("STRAIGHTEN_VERIFY_OK path=\(outPath.path)")
    }

    @MainActor
    private static func runUIVerify(outDir: URL) {
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        let vm = StudioViewModel(photoRepo: NoopVerifyPhotoRepo(), editHistoryStore: nil, screenLogicalWidth: 1728)
        let demo = SampleShootGenerator.ensureDemoShoot()
        vm.assets = demo + demo
        vm.activeAssetId = demo.first?.id
        for (i, step) in ["Exposure", "Contrast", "Shadows", "Highlights", "WB Temp", "Clarity", "Vibrance", "Straighten", "Grain", "Vignette", "Tone Curve"].enumerated() {
            var r = vm.activeRecipe
            r.tone.exposure = Double(i + 1) * 0.1
            vm.updateRecipe(r, label: step, detail: String(format: "%+.1f", r.tone.exposure), recordHistoryNow: true)
        }
        vm.lastAutoSavedAt = Date()
        vm.histogram = sampleHistogram()
        vm.hoveredRGB = SampledRGB(red: 170, green: 161, blue: 151)
        let hudPreview = ZStack {
            Color(red: 0.086, green: 0.086, blue: 0.098)
            FloatingHistogramHUDView(vm: vm, onClose: {}, onResetPosition: {})
                .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
        }
        renderPNG(hudPreview, size: CGSize(width: 244, height: 130), to: outDir.appendingPathComponent("floating_histogram_hud.png"))
        renderPNG(HistogramOverlayView(histogram: sampleHistogram(), sampledRGB: (40, 37, 31)), size: CGSize(width: 240, height: 120), to: outDir.appendingPathComponent("histogram.png"))
        renderPNG(ActionHistoryPanelView(vm: vm), size: CGSize(width: 204, height: 520), to: outDir.appendingPathComponent("history_panel.png"))
        vm.setLibraryColumnsPerRow(5)
        renderPNG(LibraryGridView(vm: vm), size: CGSize(width: 1100, height: 640), to: outDir.appendingPathComponent("library_grid_5.png"))
        vm.setLibraryColumnsPerRow(10)
        renderPNG(LibraryGridView(vm: vm), size: CGSize(width: 1500, height: 520), to: outDir.appendingPathComponent("library_grid_10.png"))
        seedUIVerifyCullData(vm: vm, demo: demo)
        renderPNG(SmartCullSheet(vm: vm), size: CGSize(width: 760, height: 560), to: outDir.appendingPathComponent("smart_cull_strict.png"))
        vm.rerankCachedCull(mode: .permissive)
        renderPNG(SmartCullSheet(vm: vm), size: CGSize(width: 760, height: 560), to: outDir.appendingPathComponent("smart_cull_permissive.png"))
        vm.setLibraryColumnsPerRow(5)
        renderPNG(LibraryGridView(vm: vm), size: CGSize(width: 1100, height: 640), to: outDir.appendingPathComponent("library_grid_culled.png"))
        print("UI_VERIFY_OK dir=\(outDir.path)")
    }

    @MainActor
    private static func seedUIVerifyCullData(vm: StudioViewModel, demo: [PhotoAssetItem]) {
        guard demo.count >= 5 else { return }
        vm.assets = Array(demo.prefix(5))
        vm.selectedAssetIds = Set(vm.assets.map(\.id))
        let now = Date()
        let inputs = [
            CullInput(id: demo[0].id, captureDate: now, metrics: PhotoQualityMetrics(sharpnessScore: 0.90, exposureScore: 0.88, framingScore: 0.85, featureVector: [1, 0, 0], contrastScore: 0.78)),
            CullInput(id: demo[1].id, captureDate: now.addingTimeInterval(0.4), metrics: PhotoQualityMetrics(sharpnessScore: 0.72, exposureScore: 0.85, framingScore: 0.82, featureVector: [0.99, 0.04, 0], contrastScore: 0.72)),
            CullInput(id: demo[2].id, captureDate: now.addingTimeInterval(30), metrics: PhotoQualityMetrics(sharpnessScore: 0.18, exposureScore: 0.80, framingScore: 0.75, featureVector: [0, 1, 0], contrastScore: 0.50)),
            CullInput(id: demo[3].id, captureDate: now.addingTimeInterval(60), metrics: PhotoQualityMetrics(sharpnessScore: 0.78, faceCount: 1, eyesOpenScore: 0.25, exposureScore: 0.82, framingScore: 0.80, featureVector: [0, 0, 1], faceQualityScore: 0.75)),
            CullInput(id: demo[4].id, captureDate: now.addingTimeInterval(90), metrics: PhotoQualityMetrics(sharpnessScore: 0.34, exposureScore: 0.75, framingScore: 0.72, featureVector: [0.3, 0.7, 0.6], contrastScore: 0.55))
        ]
        let ranked = CullScorer.rank(inputs, mode: .strict)
        vm.applyCullResults(ranked, mode: .strict, analyzedInputs: inputs, replaceExisting: true)
    }

    @MainActor
    private static func renderPNG<V: View>(_ view: V, size: CGSize, to url: URL) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).preferredColorScheme(.dark))
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let cg = rep.cgImage else { return }
        try? PrintExporter.export(CIImage(cgImage: cg), recipe: .identity, format: .png, to: url)
    }

    private static func sampleHistogram() -> RGBHistogram {
        var r = [Int](repeating: 0, count: 256)
        var g = [Int](repeating: 0, count: 256)
        var b = [Int](repeating: 0, count: 256)
        for i in 0..<256 {
            let x = Double(i) / 255.0
            r[i] = Int(800 * exp(-pow((x - 0.68) / 0.14, 2)))
            g[i] = Int(720 * exp(-pow((x - 0.56) / 0.16, 2)))
            b[i] = Int(640 * exp(-pow((x - 0.30) / 0.18, 2)) + 360 * exp(-pow((x - 0.64) / 0.12, 2)))
        }
        return RGBHistogram(red: r, green: g, blue: b, luminance: g, shadowClippedRatio: 0, highlightClippedRatio: 0, meanRed: 40, meanGreen: 37, meanBlue: 31)
    }

    var body: some Scene {
        WindowGroup("DarkLab") {
            StudioRootView(vm: vm, updateVM: updateVM, tetherVM: tetherVM)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 720)
        }
        .commands {
            CommandMenu("Library") {
                Button("AI Cull Selected Photos…") { vm.showSmartCullSheet = true }
                    .keyboardShortcut("k", modifiers: [.command, .shift])
                Divider()
                Button("Show All Photos") { vm.libraryCullFilter = .all }
                    .disabled(vm.cullResultsByAssetId.isEmpty)
                Button("Show Kept Photos") { vm.libraryCullFilter = .kept }
                    .disabled(vm.cullResultsByAssetId.isEmpty)
                Button("Show Filtered Out Photos") { vm.libraryCullFilter = .rejected }
                    .disabled(vm.cullResultsByAssetId.isEmpty)
                Divider()
                Button("Clear AI Cull Results") { vm.clearCullResults() }
                    .disabled(vm.cullResultsByAssetId.isEmpty)
            }
            CommandMenu("Develop") {
                Button("Straighten Tool") { vm.isStraightenMode.toggle() }
                    .keyboardShortcut("l", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button("Crop Tool") { vm.isCropMode.toggle() }
                    .keyboardShortcut("c", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button("WB Eyedropper") { vm.isEyedropperActive.toggle() }
                    .keyboardShortcut("w", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button("Clipping Overlay") { vm.showClipping.toggle() }
                    .keyboardShortcut("j", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button("Before / After Split") { vm.showBeforeAfter.toggle() }
                    .keyboardShortcut("\\", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button("Mask Red Overlay") { vm.showMaskOverlay.toggle() }
                    .keyboardShortcut("o", modifiers: [])
                    .disabled(vm.workspaceMode != .develop)
                Button(vm.showHistogramWindow ? "Hide Histogram Window" : "Show Histogram Window") {
                    vm.toggleHistogramWindow()
                }
                .keyboardShortcut("h", modifiers: [])
                .disabled(vm.workspaceMode != .develop)
                Button("Reset Histogram Position") {
                    vm.resetFloatingHistogramPosition()
                }
                .disabled(vm.workspaceMode != .develop)
                Divider()
                Button("Zoom In") { vm.zoomIn() }
                    .keyboardShortcut("=", modifiers: .command)
                    .disabled(vm.workspaceMode != .develop)
                Button("Zoom Out") { vm.zoomOut() }
                    .keyboardShortcut("-", modifiers: .command)
                    .disabled(vm.workspaceMode != .develop)
                Button("Zoom to Fit") { vm.zoomFit() }
                    .keyboardShortcut("0", modifiers: .command)
                    .disabled(vm.workspaceMode != .develop)
                Button("Zoom 100%") { vm.zoom100() }
                    .keyboardShortcut("1", modifiers: .command)
                    .disabled(vm.workspaceMode != .develop)
                Divider()
                Button("Reset Save Prompt Preference") { vm.savePreference = .ask }
            }
            CommandMenu("Tether") {
                Button("Shutter") { tetherVM.triggerCapture() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(vm.workspaceMode != .tether)
                Button("Eye AF") { tetherVM.triggerEyeAF() }
                    .keyboardShortcut("e", modifiers: [])
                    .disabled(vm.workspaceMode != .tether)
                Button("EV +1/3") { tetherVM.stepEV(delta: 1) }
                    .keyboardShortcut("=", modifiers: [])
                    .disabled(vm.workspaceMode != .tether)
                Button("EV -1/3") { tetherVM.stepEV(delta: -1) }
                    .keyboardShortcut("-", modifiers: [])
                    .disabled(vm.workspaceMode != .tether)
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    Task { await updateVM.checkManually() }
                }
                Button("Manage AI Model Packs…") {
                    vm.showModelPacksSheet = true
                }
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { vm.undo() }.keyboardShortcut("z", modifiers: .command)
                Button("Redo") { vm.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
            CommandGroup(after: .saveItem) {
                Button("Save Back to Apple Photos / Sidecar") {
                    vm.requestSaveActive()
                }.keyboardShortcut("s", modifiers: .command)
            }
        }
    }
}
