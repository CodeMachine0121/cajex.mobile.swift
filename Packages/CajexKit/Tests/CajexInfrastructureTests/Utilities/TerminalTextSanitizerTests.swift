import Testing
import CajexInfrastructure

@Suite("TerminalTextSanitizer")
struct TerminalTextSanitizerTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let raw: String
        let expected: String
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "移除 CSI 色彩碼", raw: "\u{1B}[31mhello\u{1B}[0m", expected: "hello"),
        .init(testDescription: "移除 OSC 視窗標題（BEL 結尾）", raw: "\u{1B}]0;title\u{07}text", expected: "text"),
        .init(testDescription: "移除 OSC 序列（ST 結尾）", raw: "\u{1B}]8;;http://x\u{1B}\\link", expected: "link"),
        .init(testDescription: "保留換行與 Tab", raw: "a\tb\nc", expected: "a\tb\nc"),
        .init(testDescription: "丟棄零散控制字元", raw: "a\u{07}b\u{08}c", expected: "abc"),
        .init(testDescription: "保留中文", raw: "完成 ✅", expected: "完成 ✅"),
    ]

    @Test("PTY 輸出轉為可讀文字", arguments: scenarios)
    func sanitize(scenario: Scenario) {
        #expect(TerminalTextSanitizer().sanitize(scenario.raw) == scenario.expected)
    }
}
