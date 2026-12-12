import Foundation
import CajexDomain

/// Encodes and decodes Connect-RPC streaming envelopes (1-byte flags + 4-byte big-endian payload length + payload).
public struct ConnectEnvelopeCodec: Sendable {
    public let endStreamFlag: UInt8 = 0x02

    public init() {}

    public func encodeFrame(payload: Data, flags: UInt8 = 0x00) -> Data {
        var length = UInt32(payload.count).bigEndian
        var framed = Data(capacity: 5 + payload.count)
        framed.append(flags)
        withUnsafeBytes(of: &length) { framed.append(contentsOf: $0) }
        framed.append(payload)
        return framed
    }

    /// Bytes `buffer` must hold before its first frame is complete (5 while the header itself is incomplete).
    /// Lets a byte-by-byte reader skip draining until a whole frame has arrived.
    public func requiredByteCount(for buffer: Data) -> Int {
        guard buffer.count >= 5 else { return 5 }
        let b0 = Int(buffer[buffer.startIndex + 1]) << 24
        let b1 = Int(buffer[buffer.startIndex + 2]) << 16
        let b2 = Int(buffer[buffer.startIndex + 3]) << 8
        let b3 = Int(buffer[buffer.startIndex + 4])
        return 5 + (b0 | b1 | b2 | b3)
    }

    /// Consumes as many complete frames as are currently available in `buffer`, mutating `buffer` to keep only trailing partial bytes.
    public func drainFrames(from buffer: inout Data) -> [(flags: UInt8, payload: Data)] {
        var frames: [(flags: UInt8, payload: Data)] = []
        while buffer.count >= 5 {
            let flags = buffer[buffer.startIndex]
            let b0 = UInt32(buffer[buffer.startIndex + 1]) << 24
            let b1 = UInt32(buffer[buffer.startIndex + 2]) << 16
            let b2 = UInt32(buffer[buffer.startIndex + 3]) << 8
            let b3 = UInt32(buffer[buffer.startIndex + 4])
            let payloadLength = Int(b0 | b1 | b2 | b3)

            guard buffer.count >= 5 + payloadLength else {
                break
            }
            let payloadStart = buffer.startIndex + 5
            let payloadEnd = payloadStart + payloadLength
            let payload = Data(buffer[payloadStart..<payloadEnd])
            buffer.removeFirst(5 + payloadLength)
            frames.append((flags: flags, payload: payload))
        }
        return frames
    }
}
