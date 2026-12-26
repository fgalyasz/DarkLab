import Darwin
import Foundation
import Network

public enum TetherTransportConstants {
    public static let bonjourServiceType = "_darklab-tether._tcp"
}

public enum LocalIPv4Resolver {
    public static func primaryLANAddress() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(first) }
        var lanCandidate: String?
        var linkLocalCandidate: String?
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            if let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.pointee.ifa_name)
                if name != "lo0", let ip = ipv4String(from: addr) {
                    if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || ip.hasPrefix("172.") {
                        if name == "en0" { return ip }
                        lanCandidate = lanCandidate ?? ip
                    } else if ip.hasPrefix("169.254.") {
                        linkLocalCandidate = linkLocalCandidate ?? ip
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return lanCandidate ?? linkLocalCandidate
    }

    private static func ipv4String(from addr: UnsafeMutablePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let res = getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        guard res == 0 else { return nil }
        let bytes = host.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

public struct TetherPeerEndpoint: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let interfaceHint: String
    public let endpoint: NWEndpoint

    public init(id: String, name: String, interfaceHint: String, endpoint: NWEndpoint) {
        self.id = id
        self.name = name
        self.interfaceHint = interfaceHint
        self.endpoint = endpoint
    }
}

public final class TetherBrowser: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tenprintsoftware.darklab.tether.browser")
    private var browser: NWBrowser?
    public var onPeersChanged: (@Sendable ([TetherPeerEndpoint]) -> Void)?

    public init() {}

    public func start() {
        stop()
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let newBrowser = NWBrowser(for: .bonjour(type: TetherTransportConstants.bonjourServiceType, domain: nil), using: params)
        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            self?.emit(results: results)
        }
        newBrowser.start(queue: queue)
        browser = newBrowser
    }

    public func stop() {
        browser?.cancel()
        browser = nil
    }

    private func emit(results: Set<NWBrowser.Result>) {
        let peers: [TetherPeerEndpoint] = results.compactMap { result in
            guard case let .service(name, _, _, _) = result.endpoint else { return nil }
            let hint = result.interfaces.first?.type == .wiredEthernet ? "USB-C" : "Wi-Fi"
            return TetherPeerEndpoint(id: "\(name)-\(hint)", name: name, interfaceHint: hint, endpoint: result.endpoint)
        }
        onPeersChanged?(peers.sorted { $0.name < $1.name })
    }
}

public final class TetherConnectionChannel: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tenprintsoftware.darklab.tether.channel")
    private var connection: NWConnection?
    private var decoder = TetherFrameDecoder()
    public var onPacket: (@Sendable (TetherPacket) -> Void)?
    public var onStateChanged: (@Sendable (Bool, String?) -> Void)?

    public init() {}

    public func connect(to endpoint: NWEndpoint) {
        disconnect()
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let conn = NWConnection(to: endpoint, using: params)
        attach(conn)
        conn.start(queue: queue)
    }

    public func connect(host: String, port: UInt16) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            onStateChanged?(false, "Invalid port \(port)")
            return
        }
        connect(to: .hostPort(host: NWEndpoint.Host(host), port: nwPort))
    }

    public func adopt(_ existing: NWConnection) {
        disconnect()
        attach(existing)
        existing.start(queue: queue)
    }

    public func disconnect() {
        connection?.cancel()
        connection = nil
        decoder.reset()
    }

    public func send(_ packet: TetherPacket) {
        guard let connection else { return }
        let wire = TetherFrameEncoder.encode(packet)
        connection.send(content: wire, completion: .contentProcessed { _ in })
    }

    public func sendControl(_ message: TetherControlMessage) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        send(TetherPacket(kind: .controlJSON, payload: data))
    }

    private func attach(_ conn: NWConnection) {
        connection = conn
        conn.stateUpdateHandler = { [weak self] state in
            self?.handleState(state)
        }
        receiveLoop(on: conn)
    }

    private func handleState(_ state: NWConnection.State) {
        switch state {
        case .ready:
            onStateChanged?(true, nil)
        case .failed(let error):
            onStateChanged?(false, error.localizedDescription)
        case .cancelled:
            onStateChanged?(false, nil)
        default:
            break
        }
    }

    private func receiveLoop(on conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty, let packets = try? self.decoder.append(data) {
                for packet in packets { self.onPacket?(packet) }
            }
            if isComplete || error != nil {
                self.onStateChanged?(false, error?.localizedDescription)
                return
            }
            self.receiveLoop(on: conn)
        }
    }
}

public final class TetherServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.tenprintsoftware.darklab.tether.server")
    private var listener: NWListener?
    public let channel = TetherConnectionChannel()
    public var onClientConnected: (@Sendable () -> Void)?
    public var onListenerStateChanged: (@Sendable (String, UInt16?) -> Void)?

    public init() {}

    public func start(serviceName: String) throws {
        try startListener(serviceName: serviceName)
    }

    public func startDirectTCPOnly() throws {
        try startListener(serviceName: nil)
    }

    private func startListener(serviceName: String?) throws {
        stop()
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let newListener = try NWListener(using: params)
        if let serviceName {
            newListener.service = NWListener.Service(name: serviceName, type: TetherTransportConstants.bonjourServiceType)
        }
        newListener.stateUpdateHandler = { [weak self] state in
            self?.emitListenerState(state, port: newListener.port?.rawValue)
        }
        newListener.newConnectionHandler = { [weak self] conn in
            self?.channel.adopt(conn)
            self?.onClientConnected?()
        }
        newListener.start(queue: queue)
        listener = newListener
    }

    private func emitListenerState(_ state: NWListener.State, port: UInt16?) {
        switch state {
        case .ready:
            onListenerStateChanged?("Ready", port)
        case .waiting(let error):
            onListenerStateChanged?("Waiting: \(error.localizedDescription)", port)
        case .failed(let error):
            onListenerStateChanged?("Failed: \(error.localizedDescription)", port)
        case .cancelled:
            onListenerStateChanged?("Stopped", nil)
        default:
            break
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        channel.disconnect()
    }
}
