import Foundation

public enum TetherConnectionState: Sendable, Equatable {
    case idle
    case discovering
    case pairing
    case connected
    case liveView
    case capturing
    case transferring
    case reconnecting
    case error(String)
}

public enum TetherSessionEvent: Sendable, Equatable {
    case startDiscovery
    case peerSelected
    case pairingSucceeded
    case pairingFailed(String)
    case capabilitiesReceived
    case firstFrameReceived
    case triggerCapture
    case captureCompleted
    case transferStarted
    case transferCompleted
    case connectionDropped
    case reconnectSucceeded
    case disconnect
    case fail(String)
}

public enum TetherSessionStateMachine {
    public static func transition(
        from state: TetherConnectionState,
        event: TetherSessionEvent
    ) -> TetherConnectionState {
        switch event {
        case .disconnect:
            return .idle
        case .fail(let message):
            return .error(message)
        case .startDiscovery:
            return .discovering
        case .peerSelected:
            return .pairing
        case .pairingSucceeded:
            return .connected
        case .pairingFailed(let reason):
            return .error(reason)
        case .capabilitiesReceived:
            return state == .pairing || state == .connected ? .connected : state
        case .firstFrameReceived:
            return state == .connected || state == .reconnecting ? .liveView : state
        case .triggerCapture:
            return state == .liveView || state == .connected ? .capturing : state
        case .captureCompleted:
            return state == .capturing ? .liveView : state
        case .transferStarted:
            return state == .capturing || state == .liveView ? .transferring : state
        case .transferCompleted:
            return state == .transferring ? .liveView : state
        case .connectionDropped:
            return state == .idle ? .idle : .reconnecting
        case .reconnectSucceeded:
            return state == .reconnecting ? .liveView : state
        }
    }
}
