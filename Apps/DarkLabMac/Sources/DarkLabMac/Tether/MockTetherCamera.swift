import AppKit
import CoreGraphics
import CoreImage
import DarkLabRender
import DarkLabTether
import Foundation

public final class MockTetherCamera: @unchecked Sendable {
    public let capabilities = CameraCapabilities.iPhone16ProMock
    private var settings = CameraSettings()
    private var focusPoint = NormalizedPoint(x: 0.5, y: 0.42)
    private var isBlackout = false
    private var frameCounter = 0
    private var timer: Timer?

    public var onFrame: (@Sendable (CGImage) -> Void)?
    public var onTelemetry: (@Sendable (TetherTelemetry) -> Void)?

    public init() {}

    public func start() {
        stop()
        emitTick()
        DispatchQueue.main.async { [weak self] in
            self?.timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                self?.emitTick()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    public func apply(settings newSettings: CameraSettings) {
        settings = CameraSettingsValidator.validated(newSettings, against: capabilities)
        emitTick()
    }

    public func applyFocus(_ command: TetherFocusCommand) {
        if let fp = command.focusPoint { focusPoint = fp }
        if let mf = command.manualLensPosition { settings.manualFocusPosition = mf }
        emitTick()
    }

    public func setBlackout(_ active: Bool) {
        isBlackout = active
        emitTick()
    }

    public func capture(request: TetherCaptureRequest) -> (TetherCaptureResult, Data) {
        let cg = renderTestFrame(width: 1440, height: 1080, tick: frameCounter)
        let ci = CIImage(cgImage: cg)
        let jpeg = (try? PrintExporter.renderData(ci, recipe: .identity, format: .jpeg, quality: 0.92)) ?? Data()
        let ext = settings.format.isRawFormat ? "DNG" : (settings.format == .jpeg ? "JPG" : "HEIC")
        let result = TetherCaptureResult(
            requestId: request.requestId,
            filename: "IMG_MOCK_\(frameCounter).\(ext)",
            format: settings.format,
            megapixels: settings.resolution.rawValue,
            savedToPhonePhotos: request.saveTarget == .iPhoneApplePhotos,
            phoneAssetLocalId: request.saveTarget == .iPhoneApplePhotos ? "mock-phasset-\(frameCounter)" : nil
        )
        return (result, jpeg)
    }

    public func currentTelemetry() -> TetherTelemetry {
        let solution = ExposureSolver.solve(
            mode: settings.exposureMode,
            targetShutterSeconds: settings.shutterSeconds,
            targetISO: settings.iso,
            evBiasThirds: settings.evBiasThirds,
            autoISOCap: settings.autoISOCap,
            meteredShutterSeconds: 1.0 / 125.0,
            meteredISO: 100,
            capabilities: capabilities
        )
        let lens = capabilities.lenses.first(where: { $0.id == settings.lensId })
        let physAperture = lens?.physicalAperture ?? 1.78
        let evOffset = settings.exposureMode == .manual
            ? log2((solution.durationSeconds * solution.iso) / ((1.0 / 125.0) * 100.0))
            : EVStepTable.evValue(forThirds: settings.evBiasThirds)
        return TetherTelemetry(
            liveShutterSeconds: solution.durationSeconds,
            liveISO: solution.iso,
            physicalAperture: settings.portrait.isEnabled ? settings.portrait.simulatedAperture : physAperture,
            exposureOffsetEV: evOffset,
            lensPosition: settings.manualFocusPosition,
            rollDegrees: sin(Double(frameCounter) * 0.08) * 1.2,
            pitchDegrees: 0.4,
            batteryLevel: 0.87,
            thermalState: "Nominal",
            availableStorageMB: 48200,
            isBlackoutActive: isBlackout,
            portraitDepthActive: settings.portrait.isEnabled
        )
    }

    private func emitTick() {
        frameCounter &+= 1
        let cg = renderTestFrame(width: 960, height: 720, tick: frameCounter)
        onFrame?(cg)
        onTelemetry?(currentTelemetry())
    }

    private func renderTestFrame(width: Int, height: Int, tick: Int) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return CIContext().createCGImage(CIImage(color: .gray), from: CGRect(x: 0, y: 0, width: width, height: height))!
        }
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        drawStudioScene(width: width, height: height, tick: tick)
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage() ?? CIContext().createCGImage(CIImage(color: .gray), from: CGRect(x: 0, y: 0, width: width, height: height))!
    }

    private func drawStudioScene(width: Int, height: Int, tick: Int) {
        let w = CGFloat(width)
        let h = CGFloat(height)
        let evShift = CGFloat(EVStepTable.evValue(forThirds: settings.evBiasThirds) * 0.12)
        let bgTop = NSColor(calibratedRed: 0.18 + evShift, green: 0.20 + evShift, blue: 0.26 + evShift, alpha: 1)
        let bgBot = NSColor(calibratedRed: 0.09 + evShift, green: 0.10 + evShift, blue: 0.13 + evShift, alpha: 1)
        NSGradient(starting: bgBot, ending: bgTop)?.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)

        let bokehRadius = settings.portrait.isEnabled ? max(4, 26 - settings.portrait.simulatedAperture * 1.4) : 4
        for i in 0..<8 {
            let bx = w * (0.12 + CGFloat(i) * 0.11)
            let by = h * (0.22 + CGFloat((i * 3) % 5) * 0.14)
            NSColor(calibratedRed: 0.92, green: 0.72, blue: 0.40, alpha: 0.22).setFill()
            NSBezierPath(ovalIn: NSRect(x: bx, y: by, width: bokehRadius * 2, height: bokehRadius * 2)).fill()
        }

        let faceRect = NSRect(x: w * 0.36, y: h * 0.24, width: w * 0.28, height: h * 0.48)
        NSColor(calibratedRed: 0.84 + evShift, green: 0.68 + evShift, blue: 0.58 + evShift, alpha: 1).setFill()
        NSBezierPath(ovalIn: faceRect).fill()

        for eyeX in [w * 0.44, w * 0.56] {
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: eyeX - 18, y: h * 0.52, width: 36, height: 20)).fill()
            NSColor(calibratedRed: 0.16, green: 0.26, blue: 0.36, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: eyeX - 9, y: h * 0.53, width: 18, height: 18)).fill()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: eyeX - 4, y: h * 0.555, width: 8, height: 8)).fill()
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: eyeX + 2, y: h * 0.57, width: 4, height: 4)).fill()
        }

        let focusScreen = NSRect(x: CGFloat(focusPoint.x) * w - 2, y: (1.0 - CGFloat(focusPoint.y)) * h - 2, width: 4, height: 4)
        NSColor.clear.setFill()
        NSBezierPath(rect: focusScreen).fill()

        let badge = "MOCK iPHONE 16 PRO • \(settings.lensId.uppercased()) • FRAME #\(tick)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.75)
        ]
        badge.draw(at: NSPoint(x: 16, y: 16), withAttributes: attrs)
    }
}
