import Foundation

public struct ExposureSolution: Sendable, Equatable {
    public let durationSeconds: Double
    public let iso: Double

    public init(durationSeconds: Double, iso: Double) {
        self.durationSeconds = durationSeconds
        self.iso = iso
    }
}

public enum ExposureSolver {
    public static func solve(
        mode: ExposureMode,
        targetShutterSeconds: Double,
        targetISO: Double,
        evBiasThirds: Int,
        autoISOCap: Double,
        meteredShutterSeconds: Double,
        meteredISO: Double,
        capabilities: CameraCapabilities
    ) -> ExposureSolution {
        let evMultiplier = pow(2.0, EVStepTable.evValue(forThirds: evBiasThirds))
        let safeMeterShutter = max(meteredShutterSeconds, capabilities.minShutterSeconds)
        let safeMeterISO = max(meteredISO, capabilities.minISO)
        let meteredProduct = safeMeterShutter * safeMeterISO * evMultiplier

        switch mode {
        case .program:
            return ExposureSolution(
                durationSeconds: clampShutter(safeMeterShutter, capabilities),
                iso: clampISO(safeMeterISO, capabilities)
            )
        case .shutterPriority:
            let shutter = ShutterStopTable.nearestStop(
                to: targetShutterSeconds,
                min: capabilities.minShutterSeconds,
                max: capabilities.maxShutterSeconds
            ).seconds
            let rawISO = meteredProduct / max(shutter, 1e-6)
            let isoCap = min(autoISOCap, capabilities.maxISO)
            return ExposureSolution(durationSeconds: shutter, iso: clampISO(min(rawISO, isoCap), capabilities))
        case .isoPriority:
            let iso = ISOStopTable.nearest(to: targetISO, min: capabilities.minISO, max: capabilities.maxISO)
            let rawShutter = meteredProduct / max(iso, 1.0)
            return ExposureSolution(durationSeconds: clampShutter(rawShutter, capabilities), iso: iso)
        case .manual:
            let shutter = ShutterStopTable.nearestStop(
                to: targetShutterSeconds,
                min: capabilities.minShutterSeconds,
                max: capabilities.maxShutterSeconds
            ).seconds
            let iso = ISOStopTable.nearest(to: targetISO, min: capabilities.minISO, max: capabilities.maxISO)
            return ExposureSolution(durationSeconds: shutter, iso: iso)
        }
    }

    private static func clampShutter(_ seconds: Double, _ caps: CameraCapabilities) -> Double {
        min(max(seconds, caps.minShutterSeconds), caps.maxShutterSeconds)
    }

    private static func clampISO(_ iso: Double, _ caps: CameraCapabilities) -> Double {
        min(max(iso, caps.minISO), caps.maxISO)
    }
}
