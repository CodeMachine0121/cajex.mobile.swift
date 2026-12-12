import Foundation
import Testing
import CajexInfrastructure

@Suite("ConnectEnvelopeCodec")
struct ConnectEnvelopeCodecTests {
    @Test("編碼後的多個封包可被完整取回，剩餘半包保留在緩衝區")
    func drainsCompleteFramesAndKeepsPartial() {
        let codec = ConnectEnvelopeCodec()
        let first = codec.encodeFrame(payload: Data("one".utf8))
        let second = codec.encodeFrame(payload: Data("two".utf8), flags: codec.endStreamFlag)
        var buffer = first + second.prefix(4)

        let firstDrain = codec.drainFrames(from: &buffer)
        #expect(firstDrain.count == 1)
        #expect(firstDrain.first?.payload == Data("one".utf8))
        #expect(buffer.count == 4)

        buffer.append(second.dropFirst(4))
        let secondDrain = codec.drainFrames(from: &buffer)
        #expect(secondDrain.first?.flags == codec.endStreamFlag)
        #expect(secondDrain.first?.payload == Data("two".utf8))
        #expect(buffer.isEmpty)
    }

    @Test("尚未收齊封包時，回報完成第一個封包所需的位元組數")
    func requiredByteCountTracksPendingFrame() {
        let codec = ConnectEnvelopeCodec()
        let frame = codec.encodeFrame(payload: Data("hello".utf8))

        #expect(codec.requiredByteCount(for: Data()) == 5)
        #expect(codec.requiredByteCount(for: frame.prefix(3)) == 5)
        #expect(codec.requiredByteCount(for: frame.prefix(6)) == 10)
        #expect(codec.requiredByteCount(for: frame) == 10)
    }
}
