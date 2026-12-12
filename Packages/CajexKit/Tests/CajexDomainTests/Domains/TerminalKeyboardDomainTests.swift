import Foundation
import Testing
import CajexDomain

@Suite("TerminalKeyboardDomain")
struct TerminalKeyboardDomainTests {
    struct KeyScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let key: TerminalKeyVo
        let applicationCursorKeys: Bool
        let expected: [UInt8]
    }

    static let keyScenarios: [KeyScenario] = [
        .init(testDescription: "Esc 送出 0x1B", key: .escape, applicationCursorKeys: false, expected: [0x1B]),
        .init(testDescription: "Tab 送出 0x09", key: .tab, applicationCursorKeys: false, expected: [0x09]),
        .init(testDescription: "Enter 送出 CR", key: .enter, applicationCursorKeys: false, expected: [0x0D]),
        .init(testDescription: "Backspace 送出 DEL", key: .backspace, applicationCursorKeys: false, expected: [0x7F]),
        .init(testDescription: "上鍵送出 ESC [ A", key: .arrowUp, applicationCursorKeys: false, expected: [0x1B, 0x5B, 0x41]),
        .init(testDescription: "下鍵送出 ESC [ B", key: .arrowDown, applicationCursorKeys: false, expected: [0x1B, 0x5B, 0x42]),
        .init(testDescription: "右鍵送出 ESC [ C", key: .arrowRight, applicationCursorKeys: false, expected: [0x1B, 0x5B, 0x43]),
        .init(testDescription: "左鍵送出 ESC [ D", key: .arrowLeft, applicationCursorKeys: false, expected: [0x1B, 0x5B, 0x44]),
        .init(testDescription: "應用程式游標模式下，上鍵送出 ESC O A", key: .arrowUp, applicationCursorKeys: true, expected: [0x1B, 0x4F, 0x41]),
        .init(testDescription: "應用程式游標模式下，左鍵送出 ESC O D", key: .arrowLeft, applicationCursorKeys: true, expected: [0x1B, 0x4F, 0x44]),
    ]

    @Test("輔助列按鍵對應到桌面終端機相同的位元組", arguments: keyScenarios)
    func encodeKey(scenario: KeyScenario) {
        var keyboard = TerminalKeyboardDomain()

        let bytes = keyboard.encode(key: scenario.key, applicationCursorKeys: scenario.applicationCursorKeys)

        #expect(bytes == Data(scenario.expected))
    }

    struct ControlScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let typed: String
        let expected: [UInt8]
    }

    static let controlScenarios: [ControlScenario] = [
        .init(testDescription: "Ctrl+C 送出 ETX", typed: "c", expected: [0x03]),
        .init(testDescription: "Ctrl+大寫 C 也送出 ETX", typed: "C", expected: [0x03]),
        .init(testDescription: "Ctrl+A 送出 0x01", typed: "a", expected: [0x01]),
        .init(testDescription: "Ctrl+Z 送出 0x1A", typed: "z", expected: [0x1A]),
        .init(testDescription: "Ctrl+[ 送出 ESC", typed: "[", expected: [0x1B]),
        .init(testDescription: "Ctrl+空白送出 NUL", typed: " ", expected: [0x00]),
        .init(testDescription: "Ctrl+? 送出 DEL", typed: "?", expected: [0x7F]),
        .init(testDescription: "無控制碼的字元原樣送出", typed: "1", expected: Array("1".utf8)),
        .init(testDescription: "非 ASCII 字元原樣送出", typed: "é", expected: Array("é".utf8)),
    ]

    @Test("按下黏滯 Ctrl 後輸入單一字元，送出對應控制碼並釋放 Ctrl", arguments: controlScenarios)
    func stickyControl(scenario: ControlScenario) {
        var keyboard = TerminalKeyboardDomain()
        keyboard.toggleControl()

        let bytes = keyboard.encode(typed: Data(scenario.typed.utf8))

        #expect(bytes == Data(scenario.expected))
        #expect(keyboard.isControlArmed == false)
    }

    @Test("未按 Ctrl 時，輸入的位元組原樣送出")
    func typedBytesPassThrough() {
        var keyboard = TerminalKeyboardDomain()
        let typed = Data("ls -la\r".utf8)

        #expect(keyboard.encode(typed: typed) == typed)
    }

    @Test("Ctrl 按下時貼上多個字元，內容原樣送出且 Ctrl 保留給下一個按鍵")
    func controlSurvivesPaste() {
        var keyboard = TerminalKeyboardDomain()
        keyboard.toggleControl()

        let pasted = keyboard.encode(typed: Data("hello".utf8))

        #expect(pasted == Data("hello".utf8))
        #expect(keyboard.isControlArmed)
        #expect(keyboard.encode(typed: Data("c".utf8)) == Data([0x03]))
    }

    @Test("再按一次 Ctrl 會取消，按特殊鍵也會釋放 Ctrl")
    func controlToggleAndRelease() {
        var keyboard = TerminalKeyboardDomain()
        keyboard.toggleControl()
        keyboard.toggleControl()
        #expect(keyboard.encode(typed: Data("c".utf8)) == Data("c".utf8))

        keyboard.toggleControl()
        #expect(keyboard.encode(key: .arrowUp) == Data([0x1B, 0x5B, 0x41]))
        #expect(keyboard.isControlArmed == false)
    }
}
