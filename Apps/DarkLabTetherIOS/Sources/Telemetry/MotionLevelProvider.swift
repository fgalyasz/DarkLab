import CoreMotion
import Foundation
import UIKit

public final class MotionLevelProvider: @unchecked Sendable {
    private let manager = CMMotionManager()
    public var onAttitude: (@Sendable (Double, Double) -> Void)?

    public init() {}

    public func start() {
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 0.2
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let rollDeg = motion.attitude.roll * 180.0 / .pi
            let pitchDeg = motion.attitude.pitch * 180.0 / .pi
            self?.onAttitude?(rollDeg, pitchDeg)
        }
    }

    public func stop() {
        manager.stopDeviceMotionUpdates()
    }

    public static func freeStorageMB() -> Int {
        let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let freeBytes = (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        return Int(freeBytes / (1024 * 1024))
    }

    public static func thermalStateName() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Nominal"
        }
    }
}
