import Foundation

public struct PairingToken: Sendable, Codable, Equatable {
    public let hostId: String
    public let pin6: String
    public let serviceName: String
    public let ipAddress: String?
    public let port: UInt16?

    public init(
        hostId: String,
        pin6: String,
        serviceName: String = "DarkLab Mac",
        ipAddress: String? = nil,
        port: UInt16? = nil
    ) {
        self.hostId = hostId
        self.pin6 = pin6
        self.serviceName = serviceName
        self.ipAddress = ipAddress
        self.port = port
    }

    public static func generate(
        serviceName: String = "DarkLab Mac",
        ipAddress: String? = nil,
        port: UInt16? = nil
    ) -> PairingToken {
        let number = Int.random(in: 0...999_999)
        let pin = String(format: "%06d", number)
        return PairingToken(hostId: UUID().uuidString, pin6: pin, serviceName: serviceName, ipAddress: ipAddress, port: port)
    }

    public func withEndpoint(ipAddress: String?, port: UInt16?) -> PairingToken {
        PairingToken(hostId: hostId, pin6: pin6, serviceName: serviceName, ipAddress: ipAddress, port: port)
    }

    public var qrPayload: String {
        var components = URLComponents()
        components.scheme = "darklab-tether"
        components.host = "pair"
        var items = [
            URLQueryItem(name: "host", value: hostId),
            URLQueryItem(name: "pin", value: pin6)
        ]
        if let ipAddress, !ipAddress.isEmpty {
            items.append(URLQueryItem(name: "ip", value: ipAddress))
        }
        if let port, port > 0 {
            items.append(URLQueryItem(name: "port", value: String(port)))
        }
        components.queryItems = items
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
        let ip = items.first(where: { $0.name == "ip" })?.value
        let port = items.first(where: { $0.name == "port" })?.value.flatMap { UInt16($0) }
        return PairingToken(hostId: host, pin6: pin, ipAddress: ip, port: port)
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
