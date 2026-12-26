import CoreGraphics
import Foundation
import Testing
@testable import DarkLabTether

@Suite("DarkLabTether Photography & Protocol Tests")
struct DarkLabTetherTests {
    @Test("ShutterStopTable nearest and 1/3-stop stepping")
    func shutterStopStepping() {
        let stop = ShutterStopTable.nearestStop(to: 1.0 / 245.0)
        #expect(stop.label == "1/250s")
        let faster = ShutterStopTable.stepped(from: stop.seconds, delta: -1, min: 1.0 / 8000.0, max: 1.0)
        #expect(faster.label == "1/320s")
        let slower = ShutterStopTable.stepped(from: stop.seconds, delta: 1, min: 1.0 / 8000.0, max: 1.0)
        #expect(slower.label == "1/200s")
        #expect(ShutterStopTable.format(0.5) == "0.5\"")
    }

    @Test("ISOStopTable and EVStepTable formatting & bounds")
    func isoAndEVTables() {
        #expect(ISOStopTable.nearest(to: 122) == 125)
        #expect(ISOStopTable.stepped(from: 100, delta: 1, min: 50, max: 3200) == 125)
        #expect(ISOStopTable.stepped(from: 50, delta: -2, min: 50, max: 3200) == 50)
        #expect(ISOStopTable.format(800) == "ISO 800")
        #expect(EVStepTable.clampThirds(20) == 9)
        #expect(EVStepTable.clampThirds(-20) == -9)
        #expect(EVStepTable.format(thirds: 0) == "0.0 EV")
        #expect(EVStepTable.format(thirds: 1) == "+0.3 EV")
        #expect(EVStepTable.format(thirds: -2) == "-0.7 EV")
    }

    @Test("ApertureStopTable 1/3-stop Portrait apertures")
    func apertureStops() {
        #expect(ApertureStopTable.nearest(to: 1.95) == 2.0)
        #expect(ApertureStopTable.stepped(from: 2.0, delta: 1) == 2.2)
        #expect(ApertureStopTable.stepped(from: 1.4, delta: -3) == 1.4)
        #expect(ApertureStopTable.format(1.8) == "f/1.8")
        #expect(ApertureStopTable.format(4.0) == "f/4")
    }

    @Test("ExposureSolver computes Shutter Priority Auto-ISO and clamps")
    func exposureSolverModes() {
        let caps = CameraCapabilities.iPhone16ProMock
        let sMode = ExposureSolver.solve(
            mode: .shutterPriority,
            targetShutterSeconds: 1.0 / 250.0,
            targetISO: 100,
            evBiasThirds: 3,
            autoISOCap: 800,
            meteredShutterSeconds: 1.0 / 125.0,
            meteredISO: 100,
            capabilities: caps
        )
        #expect(abs(sMode.durationSeconds - 1.0 / 250.0) < 0.0001)
        #expect(sMode.iso == 400)

        let isoMode = ExposureSolver.solve(
            mode: .isoPriority,
            targetShutterSeconds: 1.0 / 125.0,
            targetISO: 400,
            evBiasThirds: 0,
            autoISOCap: 1600,
            meteredShutterSeconds: 1.0 / 100.0,
            meteredISO: 100,
            capabilities: caps
        )
        #expect(isoMode.iso == 400)
        #expect(abs(isoMode.durationSeconds - 1.0 / 400.0) < 0.0005)

        let mMode = ExposureSolver.solve(
            mode: .manual,
            targetShutterSeconds: 1.0 / 500.0,
            targetISO: 800,
            evBiasThirds: 0,
            autoISOCap: 1600,
            meteredShutterSeconds: 1.0 / 60.0,
            meteredISO: 100,
            capabilities: caps
        )
        #expect(abs(mMode.durationSeconds - 1.0 / 500.0) < 0.0001)
        #expect(mMode.iso == 800)
    }

    @Test("Portrait Mode coerces ProRAW to HEIF and restricts non-depth lenses")
    func portraitMutualExclusion() {
        let caps = CameraCapabilities.iPhone16ProMock
        var settings = CameraSettings(
            lensId: "ultraWide",
            format: .proRAW,
            resolution: .mp48,
            portrait: PortraitSettings(isEnabled: true, simulatedAperture: 1.8)
        )
        settings = CameraSettingsValidator.validated(settings, against: caps)
        #expect(settings.portrait.isEnabled == true)
        #expect(settings.format == .heif)
        #expect(settings.lensId == "wide")
        #expect(settings.portrait.simulatedAperture == 1.8)
    }

    @Test("Resolution clamps to telephoto 12MP maximum")
    func resolutionClampForTele() {
        let caps = CameraCapabilities.iPhone16ProMock
        let settings = CameraSettingsValidator.validated(
            CameraSettings(lensId: "tele5x", format: .proRAW, resolution: .mp48),
            against: caps
        )
        #expect(settings.resolution == .mp12)
    }

    @Test("CoordinateMapper handles aspect-fit and front camera mirroring")
    func coordinateMapping() {
        let normal = CoordinateMapper.viewToNormalized(
            point: CGPoint(x: 200, y: 100),
            viewSize: CGSize(width: 400, height: 200),
            imageSize: CGSize(width: 400, height: 200),
            isMirrored: false
        )
        #expect(normal == NormalizedPoint(x: 0.5, y: 0.5))

        let mirrored = CoordinateMapper.viewToNormalized(
            point: CGPoint(x: 100, y: 50),
            viewSize: CGSize(width: 400, height: 200),
            imageSize: CGSize(width: 400, height: 200),
            isMirrored: true
        )
        #expect(mirrored == NormalizedPoint(x: 0.75, y: 0.25))
        #expect(CoordinateMapper.viewToNormalized(point: .zero, viewSize: .zero, imageSize: CGSize(width: 10, height: 10)) == nil)
    }

    @Test("TetherFrameDecoder handles chunk splits, coalesced packets, and invalid headers")
    func framingRoundTripAndErrors() throws {
        let msg = TetherControlMessage.pairVerify(pin6: "123456")
        let encoded1 = try TetherFrameEncoder.encodeControl(msg)
        let encoded2 = TetherFrameEncoder.encode(TetherPacket(kind: .liveFrameJPEG, payload: Data([0xFF, 0xD8, 0xFF])))
        let combined = encoded1 + encoded2

        var decoder = TetherFrameDecoder()
        let splitAt = 5
        let first = try decoder.append(combined.prefix(splitAt))
        #expect(first.isEmpty)
        let rest = try decoder.append(combined.dropFirst(splitAt))
        #expect(rest.count == 2)
        #expect(rest[0].kind == .controlJSON)
        #expect(rest[1].kind == .liveFrameJPEG)
        let decodedMsg = try JSONDecoder().decode(TetherControlMessage.self, from: rest[0].payload)
        #expect(decodedMsg == msg)

        var badDecoder = TetherFrameDecoder()
        #expect(throws: TetherFramingError.invalidMagic) {
            try badDecoder.append(Data([0x00, 0x01, 0x02, 0x03, 0x01, 0, 0, 0, 0]))
        }
        #expect(throws: TetherFramingError.invalidPacketKind(99)) {
            try badDecoder.append(Data([0x44, 0x4C, 0x54, 0x31, 99, 0, 0, 0, 0]))
        }
    }

    @Test("PairingToken QR generation, parsing, and constant-time PIN check")
    func pairingTokenRoundTrip() {
        let token = PairingToken(hostId: "mac-studio-1", pin6: "042918")
        let parsed = PairingToken.parse(qrString: token.qrPayload)
        #expect(parsed?.hostId == "mac-studio-1")
        #expect(parsed?.pin6 == "042918")
        #expect(parsed?.ipAddress == nil)
        #expect(parsed?.port == nil)
        #expect(token.matches(candidatePIN: "042918"))
        #expect(!token.matches(candidatePIN: "042919"))
        #expect(PairingToken.parse(qrString: "https://example.com") == nil)

        let direct = PairingToken(hostId: "mac-2", pin6: "734717", ipAddress: "192.168.100.75", port: 51234)
        let parsedDirect = PairingToken.parse(qrString: direct.qrPayload)
        #expect(parsedDirect?.ipAddress == "192.168.100.75")
        #expect(parsedDirect?.port == 51234)
        #expect(parsedDirect?.pin6 == "734717")
    }

    @Test("TetherSessionStateMachine transitions cleanly across lifecycle")
    func stateMachineTransitions() {
        var s: TetherConnectionState = .idle
        s = TetherSessionStateMachine.transition(from: s, event: .startDiscovery)
        #expect(s == .discovering)
        s = TetherSessionStateMachine.transition(from: s, event: .peerSelected)
        #expect(s == .pairing)
        s = TetherSessionStateMachine.transition(from: s, event: .pairingSucceeded)
        #expect(s == .connected)
        s = TetherSessionStateMachine.transition(from: s, event: .firstFrameReceived)
        #expect(s == .liveView)
        s = TetherSessionStateMachine.transition(from: s, event: .triggerCapture)
        #expect(s == .capturing)
        s = TetherSessionStateMachine.transition(from: s, event: .captureCompleted)
        #expect(s == .liveView)
        s = TetherSessionStateMachine.transition(from: s, event: .connectionDropped)
        #expect(s == .reconnecting)
        s = TetherSessionStateMachine.transition(from: s, event: .reconnectSucceeded)
        #expect(s == .liveView)
        s = TetherSessionStateMachine.transition(from: s, event: .disconnect)
        #expect(s == .idle)
    }
}
