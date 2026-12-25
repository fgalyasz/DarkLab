import Foundation

public struct PairingToken: Sendable, Codable, Equatable {
    public let hostId: String
    public let pin6: String
    public let serviceName: String

    public init(hostId: String, pin6: String, serviceName: String = "DarkLab Mac") {
        self.hostId = hostId
        self.pin6 = pin6
        self.serviceName = serviceName
    }

    public static func generate(serviceName: String = "DarkLab Mac") -> PairingToken {
        let number = Int.random(in: 0...999_999)
        let pin = String(format: "%06d", number)
        return PairingToken(hostId: UUID().uuidString, pin6: pin, serviceName: serviceName)
    }

    public var qrPayload: String {
        var components = URLComponents()
        components.scheme = "darklab-tether"
        components.host = "pair"
        components.queryItems = [
            URLQueryItem(name: "host", value: hostId),
            URLQueryItem(name: "pin", value: pin6)
        ]
        return components.string ?? "darklab-tether://pair?host=\(hostId)&pin=\(pin6)"
    }

    public static func parse(qrString: String) -> PairingToken? {
        guard let components = URLComponents(string: qrString),
              components.scheme == "darklab-tether",
              components.host == "pair",
              let items = components.queryItems else {
            return nil
        }
        let host = items.first(where: { $0.name == "host" })?.value ?? ""
        let pin = items.first(where: { $0.name == "pin" })?.value ?? ""
        guard !host.isEmpty, pin.count == 6, pin.allSatisfy(\.isNumber) else { return nil }
        return PairingToken(hostId: host, pin6: pin)
    }

    public func matches(candidatePIN: String) -> Bool {
        let a = Array(pin6.utf8)
        let b = Array(candidatePIN.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[i] ^ b[i] }
        return diff == 0
    }
}
