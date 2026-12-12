import Foundation
import Testing
import CajexDomain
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
        .init(testDescription: "移除私有模式（隱藏游標、替代畫面）", raw: "\u{1B}[?25l\u{1B}[?1049hok", expected: "ok"),
        .init(testDescription: "移除字元集指定與雙位元組跳脫", raw: "\u{1B}(Ba\u{1B}7b\u{1B}=c", expected: "abc"),
        .init(testDescription: "保留換行、Tab、CR 與 Backspace", raw: "a\tb\r\nc\u{08}d", expected: "a\tb\r\nc\u{08}d"),
        .init(
            testDescription: "保留行內編輯控制序列（游標移動、清除行）",
            raw: "\u{1B}[2K\u{1B}[1A\u{1B}[G\u{1B}[3C\u{1B}[J",
            expected: "\u{1B}[2K\u{1B}[1A\u{1B}[G\u{1B}[3C\u{1B}[J"
        ),
        .init(testDescription: "移除游標絕對定位（無法對應到捲動紀錄）", raw: "\u{1B}[5;10Hx", expected: "x"),
        .init(testDescription: "丟棄零散控制字元", raw: "a\u{07}b\u{00}c\u{7F}", expected: "abc"),
        .init(testDescription: "保留中文", raw: "完成 ✅", expected: "完成 ✅"),
    ]

    @Test("PTY 輸出轉為可讀文字", arguments: scenarios)
    func sanitize(scenario: Scenario) {
        #expect(TerminalTextSanitizer().sanitize(scenario.raw) == scenario.expected)
    }

    struct SplitScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let whole: String
        let expected: String
    }

    static let splitScenarios: [SplitScenario] = [
        .init(testDescription: "中文 UTF-8 多位元組被切斷", whole: "完成任務", expected: "完成任務"),
        .init(testDescription: "emoji 4 位元組被切斷", whole: "ok ✅🚀 done", expected: "ok ✅🚀 done"),
        .init(testDescription: "色彩碼被切斷不外洩為文字", whole: "a\u{1B}[38;5;208mb\u{1B}[0mc", expected: "abc"),
        .init(testDescription: "OSC 標題被切斷不外洩為文字", whole: "x\u{1B}]0;long window title\u{07}y", expected: "xy"),
        .init(testDescription: "行內編輯序列被切斷仍完整保留", whole: "a\u{1B}[2Kb", expected: "a\u{1B}[2Kb"),
    ]

    @Test("位元組在任意位置被切成兩段，串接結果與一次處理相同", arguments: splitScenarios)
    func sanitizeStreamAcrossSplits(scenario: SplitScenario) {
        let sanitizer = TerminalTextSanitizer()
        let bytes = Data(scenario.whole.utf8)
        for splitIndex in 0...bytes.count {
            let first = sanitizer.sanitizeStream(bytes.prefix(splitIndex))
            let second = sanitizer.sanitizeStream(first.unconsumedBytes + bytes.dropFirst(splitIndex))
            #expect(first.text + second.text == scenario.expected, "split at \(splitIndex)")
            #expect(second.unconsumedBytes.isEmpty, "split at \(splitIndex)")
        }
    }
}
