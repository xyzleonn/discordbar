import Testing
import Foundation
@testable import DiscordBar

struct FrameCodecTests {
    @Test func encodeLayoutIsLittleEndian() {
        let data = FrameCodec.encode(opcode: 1, payload: Data("{}".utf8))
        #expect(Array(data) == [1, 0, 0, 0, 2, 0, 0, 0, 0x7B, 0x7D])
    }

    @Test func decodesCombinedFrames() throws {
        var d = FrameDecoder()
        let bytes = FrameCodec.encode(opcode: 1, payload: Data("a".utf8)) + FrameCodec.encode(opcode: 3, payload: Data("bc".utf8))
        let frames = try d.append(bytes)
        #expect(frames == [Frame(opcode: 1, payload: Data("a".utf8)), Frame(opcode: 3, payload: Data("bc".utf8))])
    }

    @Test func decodesPartialFrameByteByByte() throws {
        var d = FrameDecoder()
        var out: [Frame] = []
        for b in FrameCodec.encode(opcode: 1, payload: Data("hello".utf8)) {
            out += try d.append([b])
        }
        #expect(out == [Frame(opcode: 1, payload: Data("hello".utf8))])
    }

    @Test func rejectsOversizedPayload() {
        var d = FrameDecoder()
        let header: [UInt8] = [1, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0x7F]
        #expect(throws: FrameError.self) { try d.append(header) }
    }

    @Test func emptyPayloadFrame() throws {
        var d = FrameDecoder()
        let f = try d.append(FrameCodec.encode(opcode: 4, payload: Data()))
        #expect(f == [Frame(opcode: 4, payload: Data())])
    }
}
