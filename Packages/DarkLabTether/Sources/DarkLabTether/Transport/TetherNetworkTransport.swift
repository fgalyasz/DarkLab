import Foundation
import Network

public enum TetherTransportConstants {
    public static let bonjourServiceType = "_darklab-tether._tcp"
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

    public init() {}

    public func start(serviceName: String) throws {
        stop()
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        let newListener = try NWListener(using: params)
        newListener.service = NWListener.Service(name: serviceName, type: TetherTransportConstants.bonjourServiceType)
        newListener.newConnectionHandler = { [weak self] conn in
            self?.channel.adopt(conn)
            self?.onClientConnected?()
        }
        newListener.start(queue: queue)
        listener = newListener
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        channel.disconnect()
    }
}
