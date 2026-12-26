import AppKit
import DarkLabAI
import DarkLabCore
import DarkLabRender
import DarkLabTether
import Metal
import SwiftUI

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

    var body: some Scene {
        WindowGroup("DarkLab") {
            StudioRootView(vm: vm, updateVM: updateVM, tetherVM: tetherVM)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 720)
        }
        .commands {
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
