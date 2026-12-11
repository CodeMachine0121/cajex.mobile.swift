import Foundation
import Testing
import CajexInfrastructure

@Suite("CajexInfrastructure Tests")
struct CajexInfrastructureTests {
    @Test("ConnectEnvelopeCodec round-trips multi-frame streams with partial byte delivery")
    func connectEnvelopeFraming() {
        let codec = ConnectEnvelopeCodec()
        let firstPayload = Data("{\"data\":\"aGVsbG8=\"}".utf8)
        let endPayload = Data("{}".utf8)
        let combined = codec.encodeFrame(payload: firstPayload, flags: 0x00)
            + codec.encodeFrame(payload: endPayload, flags: ConnectEnvelopeCodec.endStreamFlag)

        var buffer = Data()
        var decoded: [(flags: UInt8, payload: Data)] = []
        for byte in combined {
            buffer.append(byte)
            decoded.append(contentsOf: codec.drainFrames(from: &buffer))
        }

        #expect(buffer.isEmpty)
        #expect(decoded.count == 2)
        #expect(decoded[0].flags == 0x00)
        #expect(decoded[0].payload == firstPayload)
        #expect(decoded[1].flags == ConnectEnvelopeCodec.endStreamFlag)
        #expect(decoded[1].payload == endPayload)
    }

    @Test("TerminalTextSanitizer strips ANSI CSI and OSC escape codes while keeping readable text")
    func terminalSanitizerStripsAnsiCodes() {
        let sanitizer = TerminalTextSanitizer()
        let raw = "\u{001B}[32mPASS\u{001B}[0m test suite\n\u{001B}]0;window title\u{0007}line 2"
        #expect(sanitizer.sanitize(raw) == "PASS test suite\nline 2")
    }
}
