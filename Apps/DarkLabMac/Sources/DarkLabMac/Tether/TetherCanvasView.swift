import CoreImage
import DarkLabCore
import DarkLabRender
import DarkLabTether
import SwiftUI

public enum TetherGridKind: String, Sendable, CaseIterable {
    case off = "Off"
    case thirds = "Thirds"
    case golden = "Golden"
    case center = "Center"
}

public struct TetherCanvasView: View {
    public let previewCG: CGImage?
    public let settings: CameraSettings
    public let capabilities: CameraCapabilities
    public let telemetry: TetherTelemetry
    public let histogram: RGBHistogram
    public let focusPoint: NormalizedPoint
    public let exposurePoint: NormalizedPoint?
    public let detectedEyes: [NormalizedPoint]
    public let showLoupe: Bool
    public let loupeScale: Double
    public let focusPeaking: Bool
    public let peakingColor: FocusPeakingColor
    public let zebraHighlights: Bool
    public let gridKind: TetherGridKind
    public let countdownSeconds: Int?
    public let isContinuityFallback: Bool
    public let onTapFocus: (NormalizedPoint, Bool) -> Void

    public init(
        previewCG: CGImage?,
        settings: CameraSettings,
        capabilities: CameraCapabilities,
        telemetry: TetherTelemetry,
        histogram: RGBHistogram,
        focusPoint: NormalizedPoint,
        exposurePoint: NormalizedPoint?,
        detectedEyes: [NormalizedPoint],
        showLoupe: Bool,
        loupeScale: Double,
        focusPeaking: Bool,
        peakingColor: FocusPeakingColor,
        zebraHighlights: Bool,
        gridKind: TetherGridKind,
        countdownSeconds: Int?,
        isContinuityFallback: Bool = false,
        onTapFocus: @escaping (NormalizedPoint, Bool) -> Void
    ) {
        self.previewCG = previewCG
        self.settings = settings
        self.capabilities = capabilities
        self.telemetry = telemetry
        self.histogram = histogram
        self.focusPoint = focusPoint
        self.exposurePoint = exposurePoint
        self.detectedEyes = detectedEyes
        self.showLoupe = showLoupe
        self.loupeScale = loupeScale
        self.focusPeaking = focusPeaking
        self.peakingColor = peakingColor
        self.zebraHighlights = zebraHighlights
        self.gridKind = gridKind
        self.countdownSeconds = countdownSeconds
        self.isContinuityFallback = isContinuityFallback
        self.onTapFocus = onTapFocus
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.black
                if let displayCG = processedDisplayCG {
                    GeometryReader { geo in
                        let imgSize = CGSize(width: displayCG.width, height: displayCG.height)
                        let fitRect = CoordinateMapper.aspectFitRect(imageSize: imgSize, in: geo.size)
                        ZStack(alignment: .topLeading) {
                            Image(decorative: displayCG, scale: 1.0)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onEnded { value in
                                            let isShift = NSEvent.modifierFlags.contains(.shift)
                                            let isFront = capabilities.lenses.first(where: { $0.id == settings.lensId })?.kind == .front
                                            if let norm = CoordinateMapper.viewToNormalized(
                                                point: value.location,
                                                viewSize: geo.size,
                                                imageSize: imgSize,
                                                isMirrored: isFront
                                            ) {
                                                onTapFocus(norm, isShift)
                                            }
                                        }
                                )

                            gridOverlay(in: fitRect)
                            eyeMarkersOverlay(in: fitRect)
                            focusReticleOverlay(in: fitRect)
                            horizonLevelOverlay(in: fitRect)
                        }
                    }
                } else {
                    emptyViewfinderPlaceholder
                }

                HistogramOverlayView(histogram: histogram)
                    .padding(14)

                if showLoupe, let cg = previewCG {
                    loupeOverlay(from: cg)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(14)
                }

                if let countdown = countdownSeconds {
                    Text("\(countdown)")
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                        .padding(28)
                        .background(.ultraThinMaterial, in: Circle())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            viewfinderHUDBar
        }
    }

    private var processedDisplayCG: CGImage? {
        guard let previewCG else { return nil }
        guard focusPeaking || zebraHighlights else { return previewCG }
        let ci = CIImage(cgImage: previewCG)
        let overlaid = FocusPeakingRenderer.renderOverlay(
            on: ci,
            focusPeaking: focusPeaking,
            peakingColor: peakingColor,
            zebraHighlights: zebraHighlights
        )
        return MetalKernelLibrary.shared.ciContext.createCGImage(overlaid, from: overlaid.extent) ?? previewCG
    }

    private var emptyViewfinderPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 46))
                .foregroundStyle(.secondary)
            Text("Connect an iPhone or select Mock Pro Camera to start Live View")
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func gridOverlay(in rect: CGRect) -> some View {
        if gridKind != .off {
            Path { path in
                switch gridKind {
                case .thirds:
                    for i in 1...2 {
                        let x = rect.minX + rect.width * CGFloat(i) / 3.0
                        let y = rect.minY + rect.height * CGFloat(i) / 3.0
                        path.move(to: CGPoint(x: x, y: rect.minY))
                        path.addLine(to: CGPoint(x: x, y: rect.maxY))
                        path.move(to: CGPoint(x: rect.minX, y: y))
                        path.addLine(to: CGPoint(x: rect.maxX, y: y))
                    }
                case .golden:
                    for ratio in [0.382, 0.618] {
                        let x = rect.minX + rect.width * ratio
                        let y = rect.minY + rect.height * ratio
                        path.move(to: CGPoint(x: x, y: rect.minY))
                        path.addLine(to: CGPoint(x: x, y: rect.maxY))
                        path.move(to: CGPoint(x: rect.minX, y: y))
                        path.addLine(to: CGPoint(x: rect.maxX, y: y))
                    }
                case .center:
                    path.move(to: CGPoint(x: rect.midX - 18, y: rect.midY))
                    path.addLine(to: CGPoint(x: rect.midX + 18, y: rect.midY))
                    path.move(to: CGPoint(x: rect.midX, y: rect.midY - 18))
                    path.addLine(to: CGPoint(x: rect.midX, y: rect.midY + 18))
                case .off:
                    break
                }
            }
            .stroke(.white.opacity(0.35), lineWidth: 1)
            .allowsHitTesting(false)
        }
    }

    private func eyeMarkersOverlay(in rect: CGRect) -> some View {
        ForEach(Array(detectedEyes.enumerated()), id: \.offset) { _, eye in
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.green.opacity(0.85), lineWidth: 1.5)
                .frame(width: 26, height: 18)
                .position(x: rect.minX + eye.x * rect.width, y: rect.minY + eye.y * rect.height)
                .allowsHitTesting(false)
        }
    }

    private func focusReticleOverlay(in rect: CGRect) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color(red: 0.83, green: 0.64, blue: 0.35), lineWidth: 2)
                .frame(width: 54, height: 54)
                .position(x: rect.minX + focusPoint.x * rect.width, y: rect.minY + focusPoint.y * rect.height)
            if let exp = exposurePoint {
                Circle()
                    .stroke(Color.cyan, lineWidth: 1.5)
                    .frame(width: 34, height: 34)
                    .position(x: rect.minX + exp.x * rect.width, y: rect.minY + exp.y * rect.height)
            }
        }
        .allowsHitTesting(false)
    }

    private func horizonLevelOverlay(in rect: CGRect) -> some View {
        let levelOk = abs(telemetry.rollDegrees) < 0.8
        return Rectangle()
            .fill(levelOk ? Color.green.opacity(0.75) : Color.white.opacity(0.55))
            .frame(width: 90, height: 2)
            .rotationEffect(.degrees(telemetry.rollDegrees))
            .position(x: rect.midX, y: rect.maxY - 22)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func loupeOverlay(from cg: CGImage) -> some View {
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let cropSize = min(w, h) / max(loupeScale * 1.4, 2.0)
        let cx = focusPoint.x * w
        let cy = focusPoint.y * h
        let cropRect = CGRect(
            x: min(max(cx - cropSize * 0.5, 0), max(0, w - cropSize)),
            y: min(max(cy - cropSize * 0.5, 0), max(0, h - cropSize)),
            width: cropSize,
            height: cropSize
        )
        if let cropped = cg.cropping(to: cropRect) {
            VStack(alignment: .leading, spacing: 4) {
                Text("EYE LOUPE \(Int(loupeScale * 100))%")
                    .font(.caption2.monospaced().bold())
                    .foregroundStyle(Color(red: 0.83, green: 0.64, blue: 0.35))
                Image(decorative: cropped, scale: 1.0)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: 170, height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color(red: 0.83, green: 0.64, blue: 0.35), lineWidth: 1.5)
                    )
            }
            .padding(8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var viewfinderHUDBar: some View {
        if isContinuityFallback {
            return AnyView(
                HStack(spacing: 12) {
                    Text("CONTINUITY")
                        .font(.caption.monospaced().bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                    Text("Preview Only · Mac Eye AF / Loupe / Peaking / Zebra / Shutter active")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Color(red: 0.08, green: 0.08, blue: 0.10))
            )
        }
        let lens = capabilities.lenses.first(where: { $0.id == settings.lensId })
        let focal = lens.map { "\($0.focalLengthMM)mm" } ?? "24mm"
        let apertureText = settings.portrait.isEnabled
            ? "Portrait \(ApertureStopTable.format(settings.portrait.simulatedAperture))"
            : ApertureStopTable.format(telemetry.physicalAperture)
        return AnyView(HStack(spacing: 14) {
            Text(settings.exposureMode.shortCode)
                .font(.caption.monospaced().bold())
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color(red: 0.83, green: 0.64, blue: 0.35).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
            Text(ShutterStopTable.format(telemetry.liveShutterSeconds)).font(.caption.monospaced().bold())
            Text(apertureText).font(.caption.monospaced().bold())
                .foregroundStyle(settings.portrait.isEnabled ? Color(red: 0.83, green: 0.64, blue: 0.35) : .primary)
            Text(ISOStopTable.format(telemetry.liveISO)).font(.caption.monospaced().bold())
            Text(String(format: "%+.1f EV", telemetry.exposureOffsetEV)).font(.caption.monospaced())
                .foregroundStyle(abs(telemetry.exposureOffsetEV) > 1.3 ? .orange : .secondary)
            Divider().frame(height: 14)
            Text("\(focal) · \(settings.format.displayName) \(settings.resolution.label)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            Spacer()
            Text("Bat \(Int(telemetry.batteryLevel * 100))% · \(telemetry.thermalState)")
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(red: 0.08, green: 0.08, blue: 0.10)))
    }
}
