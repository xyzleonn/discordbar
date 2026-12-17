import Foundation

enum Opcode: UInt32, Sendable {
    case handshake = 0
    case frame = 1
    case close = 2
    case ping = 3
    case pong = 4
}

/// One IPC frame: 4 byte opcode (LE) + 4 byte payload length (LE) + payload.
struct Frame: Equatable, Sendable {
    var opcode: UInt32
    var payload: Data
}

enum FrameError: Error, Equatable {
    case payloadTooLarge(Int)
}

enum FrameCodec {
    static let maxPayload = 16 * 1024 * 1024

    static func encode(opcode: UInt32, payload: Data) -> Data {
        var out = Data(capacity: 8 + payload.count)
        out.append(contentsOf: le(opcode))
        out.append(contentsOf: le(UInt32(truncatingIfNeeded: payload.count)))
        out.append(payload)
        return out
    }

    private static func le(_ v: UInt32) -> [UInt8] {
        [UInt8(truncatingIfNeeded: v), UInt8(truncatingIfNeeded: v >> 8),
         UInt8(truncatingIfNeeded: v >> 16), UInt8(truncatingIfNeeded: v >> 24)]
    }
}

/// Incremental decoder: handles partial reads and several frames per read.
struct FrameDecoder {
    private var buffer: [UInt8] = []

    mutating func append(_ bytes: some Sequence<UInt8>) throws -> [Frame] {
        buffer.append(contentsOf: bytes)
        var frames: [Frame] = []
        while buffer.count >= 8 {
            let opcode = readLE(0)
            let length = Int(readLE(4))
            if length > FrameCodec.maxPayload {
                buffer.removeAll()
                throw FrameError.payloadTooLarge(length)
            }
            guard buffer.count >= 8 + length else { break }
            frames.append(Frame(opcode: opcode, payload: Data(buffer[8..<(8 + length)])))
            buffer.removeSubrange(0..<(8 + length))
        }
        return frames
    }

    private func readLE(_ offset: Int) -> UInt32 {
        UInt32(buffer[offset]) | UInt32(buffer[offset + 1]) << 8
            | UInt32(buffer[offset + 2]) << 16 | UInt32(buffer[offset + 3]) << 24
    }
}
