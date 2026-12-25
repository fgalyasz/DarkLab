import Foundation

public struct ShutterStop: Sendable, Codable, Equatable {
    public let seconds: Double
    public let label: String

    public init(seconds: Double, label: String) {
        self.seconds = seconds
        self.label = label
    }
}

public enum ShutterStopTable {
    public static let stops: [ShutterStop] = [
        ShutterStop(seconds: 1.0 / 8000.0, label: "1/8000s"),
        ShutterStop(seconds: 1.0 / 6400.0, label: "1/6400s"),
        ShutterStop(seconds: 1.0 / 5000.0, label: "1/5000s"),
        ShutterStop(seconds: 1.0 / 4000.0, label: "1/4000s"),
        ShutterStop(seconds: 1.0 / 3200.0, label: "1/3200s"),
        ShutterStop(seconds: 1.0 / 2500.0, label: "1/2500s"),
        ShutterStop(seconds: 1.0 / 2000.0, label: "1/2000s"),
        ShutterStop(seconds: 1.0 / 1600.0, label: "1/1600s"),
        ShutterStop(seconds: 1.0 / 1250.0, label: "1/1250s"),
        ShutterStop(seconds: 1.0 / 1000.0, label: "1/1000s"),
        ShutterStop(seconds: 1.0 / 800.0, label: "1/800s"),
        ShutterStop(seconds: 1.0 / 640.0, label: "1/640s"),
        ShutterStop(seconds: 1.0 / 500.0, label: "1/500s"),
        ShutterStop(seconds: 1.0 / 400.0, label: "1/400s"),
        ShutterStop(seconds: 1.0 / 320.0, label: "1/320s"),
        ShutterStop(seconds: 1.0 / 250.0, label: "1/250s"),
        ShutterStop(seconds: 1.0 / 200.0, label: "1/200s"),
        ShutterStop(seconds: 1.0 / 160.0, label: "1/160s"),
        ShutterStop(seconds: 1.0 / 125.0, label: "1/125s"),
        ShutterStop(seconds: 1.0 / 100.0, label: "1/100s"),
        ShutterStop(seconds: 1.0 / 80.0, label: "1/80s"),
        ShutterStop(seconds: 1.0 / 60.0, label: "1/60s"),
        ShutterStop(seconds: 1.0 / 50.0, label: "1/50s"),
        ShutterStop(seconds: 1.0 / 40.0, label: "1/40s"),
        ShutterStop(seconds: 1.0 / 30.0, label: "1/30s"),
        ShutterStop(seconds: 1.0 / 25.0, label: "1/25s"),
        ShutterStop(seconds: 1.0 / 20.0, label: "1/20s"),
        ShutterStop(seconds: 1.0 / 15.0, label: "1/15s"),
        ShutterStop(seconds: 1.0 / 13.0, label: "1/13s"),
        ShutterStop(seconds: 1.0 / 10.0, label: "1/10s"),
        ShutterStop(seconds: 1.0 / 8.0, label: "1/8s"),
        ShutterStop(seconds: 1.0 / 6.0, label: "1/6s"),
        ShutterStop(seconds: 1.0 / 5.0, label: "1/5s"),
        ShutterStop(seconds: 1.0 / 4.0, label: "1/4s"),
        ShutterStop(seconds: 0.3, label: "0.3\""),
        ShutterStop(seconds: 0.4, label: "0.4\""),
        ShutterStop(seconds: 0.5, label: "0.5\""),
        ShutterStop(seconds: 0.6, label: "0.6\""),
        ShutterStop(seconds: 0.8, label: "0.8\""),
        ShutterStop(seconds: 1.0, label: "1\"")
    ]

    public static func nearestStop(to seconds: Double, min minSeconds: Double = 1.0 / 8000.0, max maxSeconds: Double = 1.0) -> ShutterStop {
        let clamped = Swift.min(Swift.max(seconds, minSeconds), maxSeconds)
        return validStops(min: minSeconds, max: maxSeconds).min {
            abs(log2($0.seconds) - log2(clamped)) < abs(log2($1.seconds) - log2(clamped))
        } ?? ShutterStop(seconds: clamped, label: format(clamped))
    }

    public static func stepped(from seconds: Double, delta: Int, min minSeconds: Double, max maxSeconds: Double) -> ShutterStop {
        let list = validStops(min: minSeconds, max: maxSeconds)
        guard !list.isEmpty else { return ShutterStop(seconds: seconds, label: format(seconds)) }
        let idx = list.enumerated().min {
            abs(log2($0.element.seconds) - log2(seconds)) < abs(log2($1.element.seconds) - log2(seconds))
        }?.offset ?? 0
        let next = Swift.min(Swift.max(idx + delta, 0), list.count - 1)
        return list[next]
    }

    public static func validStops(min minSeconds: Double, max maxSeconds: Double) -> [ShutterStop] {
        stops.filter { $0.seconds >= minSeconds * 0.99 && $0.seconds <= maxSeconds * 1.01 }
    }

    public static func format(_ seconds: Double) -> String {
        if seconds >= 0.3 { return String(format: "%.1f\"", seconds) }
        let denom = Int((1.0 / Swift.max(seconds, 1e-5)).rounded())
        return "1/\(Swift.max(denom, 1))s"
    }
}

public enum ISOStopTable {
    public static let values: [Double] = [
        50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200
    ]

    public static func nearest(to iso: Double, min minISO: Double = 50, max maxISO: Double = 3200) -> Double {
        let clamped = Swift.min(Swift.max(iso, minISO), maxISO)
        let list = validValues(min: minISO, max: maxISO)
        return list.min { abs(log2($0) - log2(clamped)) < abs(log2($1) - log2(clamped)) } ?? clamped
    }

    public static func stepped(from iso: Double, delta: Int, min minISO: Double, max maxISO: Double) -> Double {
        let list = validValues(min: minISO, max: maxISO)
        guard !list.isEmpty else { return Swift.min(Swift.max(iso, minISO), maxISO) }
        let idx = list.enumerated().min { abs(log2($0.element) - log2(iso)) < abs(log2($1.element) - log2(iso)) }?.offset ?? 0
        let next = Swift.min(Swift.max(idx + delta, 0), list.count - 1)
        return list[next]
    }

    public static func validValues(min minISO: Double, max maxISO: Double) -> [Double] {
        values.filter { $0 >= minISO - 0.5 && $0 <= maxISO + 0.5 }
    }

    public static func format(_ iso: Double) -> String {
        "ISO \(Int(iso.rounded()))"
    }
}

public enum EVStepTable {
    public static let minThirds = -9
    public static let maxThirds = 9

    public static func clampThirds(_ thirds: Int) -> Int {
        Swift.min(Swift.max(thirds, minThirds), maxThirds)
    }

    public static func evValue(forThirds thirds: Int) -> Double {
        Double(clampThirds(thirds)) / 3.0
    }

    public static func format(thirds: Int) -> String {
        let value = evValue(forThirds: thirds)
        if thirds == 0 { return "0.0 EV" }
        return String(format: "%+.1f EV", value)
    }
}

public enum ApertureStopTable {
    public static let values: [Double] = [
        1.4, 1.6, 1.8, 2.0, 2.2, 2.5, 2.8, 3.2, 3.5, 4.0, 4.5, 5.0,
        5.6, 6.3, 7.1, 8.0, 9.0, 10.0, 11.0, 13.0, 14.0, 16.0
    ]

    public static func nearest(to aperture: Double) -> Double {
        let clamped = Swift.min(Swift.max(aperture, 1.4), 16.0)
        return values.min { abs($0 - clamped) < abs($1 - clamped) } ?? clamped
    }

    public static func stepped(from aperture: Double, delta: Int) -> Double {
        let idx = values.enumerated().min { abs($0.element - aperture) < abs($1.element - aperture) }?.offset ?? 0
        let next = Swift.min(Swift.max(idx + delta, 0), values.count - 1)
        return values[next]
    }

    public static func format(_ aperture: Double) -> String {
        let rounded = (aperture * 10).rounded() / 10
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "f/%.0f", rounded)
        }
        return String(format: "f/%.1f", rounded)
    }
}
