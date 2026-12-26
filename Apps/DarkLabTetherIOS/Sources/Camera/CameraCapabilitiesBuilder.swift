import AVFoundation
import DarkLabTether
import UIKit

public enum CameraCapabilitiesBuilder {
    public static func build(attachedPhotoOutput: AVCapturePhotoOutput? = nil) -> CameraCapabilities {
        let lenses = discoverLenses()
        let supportsProRAW = attachedPhotoOutput?.isAppleProRAWSupported ?? false
        var formats: [CaptureFormat] = [.heif, .jpeg]
        if supportsProRAW {
            formats.insert(.proRAW, at: 0)
            formats.append(.bayerRAW)
            formats.append(.proRAWPlusHEIF)
        }
        let maxMP = lenses.map(\.maxMegapixels).max() ?? 12
        var resolutions: [ResolutionPreset] = [.mp12]
        if maxMP >= 24 { resolutions.append(.mp24) }
        if maxMP >= 48 { resolutions.append(.mp48) }

        let back = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        return CameraCapabilities(
            deviceName: UIDevice.current.name,
            modelIdentifier: UIDevice.current.model,
            lenses: lenses,
            supportedFormats: formats,
            supportedResolutions: resolutions,
            supportsProRAW: supportsProRAW,
            supportsPortraitDepth: lenses.contains(where: \.supportsDepth),
            minISO: Double(back?.activeFormat.minISO ?? 50),
            maxISO: Double(back?.activeFormat.maxISO ?? 3200),
            minShutterSeconds: back?.activeFormat.minExposureDuration.seconds ?? (1.0 / 8000.0),
            maxShutterSeconds: min(back?.activeFormat.maxExposureDuration.seconds ?? 1.0, 1.0),
            hasFlash: back?.hasFlash ?? true,
            hasTorch: back?.hasTorch ?? true
        )
    }

    public static func discoverLenses() -> [LensOption] {
        let types: [(AVCaptureDevice.DeviceType, AVCaptureDevice.Position, String, LensKind, String, Int, Double, Bool)] = [
            (.builtInUltraWideCamera, .back, "ultraWide", .ultraWide, "0.5×", 13, 0.5, false),
            (.builtInWideAngleCamera, .back, "wide", .wide, "1×", 24, 1.0, true),
            (.builtInTelephotoCamera, .back, "tele", .telephoto, "Tele", 77, 3.0, true),
            (.builtInWideAngleCamera, .front, "front", .front, "Front", 23, 1.0, true)
        ]
        var result: [LensOption] = []
        for (type, pos, id, kind, label, focal, zoom, depthFallback) in types {
            let session = AVCaptureDevice.DiscoverySession(deviceTypes: [type], mediaType: .video, position: pos)
            guard let dev = session.devices.first else { continue }
            let maxDim = dev.activeFormat.supportedMaxPhotoDimensions.map { Int($0.width * $0.height / 1_000_000) }.max() ?? 12
            let roundedMP = maxDim >= 40 ? 48 : (maxDim >= 20 ? 24 : 12)
            result.append(LensOption(
                id: id,
                kind: kind,
                label: label,
                focalLengthMM: focal,
                zoomFactor: zoom,
                physicalAperture: Double(dev.lensAperture),
                supportsDepth: depthFallback || !dev.activeFormat.supportedDepthDataFormats.isEmpty,
                maxMegapixels: roundedMP
            ))
        }
        if result.isEmpty {
            return CameraCapabilities.iPhone16ProMock.lenses
        }
        return result
    }
}
