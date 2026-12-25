import Foundation

public enum TetherPacketKind: UInt8, Sendable, Codable, Equatable {
    case controlJSON = 1
    case liveFrameJPEG = 2
    case captureReviewJPEG = 3
    case captureFullAsset = 4
}

public struct TetherPacket: Sendable, Equatable {
    public let kind: TetherPacketKind
    public let payload: Data

    public init(kind: TetherPacketKind, payload: Data) {
        self.kind = kind
        self.payload = payload
    }
}

public enum TetherFramingError: Error, Sendable, Equatable {
    case invalidMagic
    case invalidPacketKind(UInt8)
    case payloadTooLarge(UInt32)
}

public enum TetherFrameEncoder {
    public static let magic: [UInt8] = [0x44, 0x4C, 0x54, 0x31]
    public static let headerSize = 9
    public static let maxPayloadBytes: UInt32 = 128 * 1024 * 1024

    public static func encode(_ packet: TetherPacket) -> Data {
        var data = Data(capacity: headerSize + packet.payload.count)
        data.append(contentsOf: magic)
        data.append(packet.kind.rawValue)
        var lengthBE = UInt32(packet.payload.count).bigEndian
        withUnsafeBytes(of: &lengthBE) { data.append(contentsOf: $0) }
        data.append(packet.payload)
        return data
    }

    public static func encodeControl(_ message: TetherControlMessage) throws -> Data {
        let json = try JSONEncoder().encode(message)
        return encode(TetherPacket(kind: .controlJSON, payload: json))
    }
}

public struct TetherFrameDecoder: Sendable {
    private var buffer = Data()

    public init() {}

    public mutating func append(_ chunk: Data) throws -> [TetherPacket] {
        buffer.append(chunk)
        var packets: [TetherPacket] = []
        while let packet = try nextPacket() {
            packets.append(packet)
        }
        return packets
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    private mutating func nextPacket() throws -> TetherPacket? {
        guard buffer.count >= TetherFrameEncoder.headerSize else { return nil }
        let start = buffer.startIndex
        let magicSlice = Array(buffer[start..<(start + 4)])
        guard magicSlice == TetherFrameEncoder.magic else {
            buffer.removeAll()
            throw TetherFramingError.invalidMagic
        }
        let kindByte = buffer[start + 4]
        guard let kind = TetherPacketKind(rawValue: kindByte) else {
            buffer.removeAll()
            throw TetherFramingError.invalidPacketKind(kindByte)
        }
        let length = readUInt32BE(at: start + 5)
        guard length <= TetherFrameEncoder.maxPayloadBytes else {
            buffer.removeAll()
            throw TetherFramingError.payloadTooLarge(length)
        }
        let totalLength = TetherFrameEncoder.headerSize + Int(length)
        guard buffer.count >= totalLength else { return nil }
        let payload = Data(buffer[(start + TetherFrameEncoder.headerSize)..<(start + totalLength)])
        buffer.removeSubrange(start..<(start + totalLength))
        return TetherPacket(kind: kind, payload: payload)
    }

    private func readUInt32BE(at index: Data.Index) -> UInt32 {
        let b0 = UInt32(buffer[index]) << 24
        let b1 = UInt32(buffer[index + 1]) << 16
        let b2 = UInt32(buffer[index + 2]) << 8
        let b3 = UInt32(buffer[index + 3])
        return b0 | b1 | b2 | b3
    }
}
