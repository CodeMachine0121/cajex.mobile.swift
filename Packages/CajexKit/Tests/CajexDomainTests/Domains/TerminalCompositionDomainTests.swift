import Foundation
import Testing
import CajexDomain

@Suite("TerminalCompositionDomain")
struct TerminalCompositionDomainTests {
    struct DeleteScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let markedText: String
        let selectedLocation: Int
        let selectedLength: Int
        let expectedText: String
        let expectedLocation: Int
        let expectedComposing: Bool
    }

    static let deleteScenarios: [DeleteScenario] = [
        .init(testDescription: "注音組字中退格，刪掉聲調", markedText: "ㄋㄧˇ", selectedLocation: 3, selectedLength: 0,
              expectedText: "ㄋㄧ", expectedLocation: 2, expectedComposing: true),
        .init(testDescription: "刪掉最後一個注音後，不再組字", markedText: "ㄋ", selectedLocation: 1, selectedLength: 0,
              expectedText: "", expectedLocation: 0, expectedComposing: false),
        .init(testDescription: "游標在組字中間時，刪掉游標前的字", markedText: "ㄋㄧˇ", selectedLocation: 1, selectedLength: 0,
              expectedText: "ㄧˇ", expectedLocation: 0, expectedComposing: true),
        .init(testDescription: "游標在組字開頭時，組字不變", markedText: "ㄋㄧ", selectedLocation: 0, selectedLength: 0,
              expectedText: "ㄋㄧ", expectedLocation: 0, expectedComposing: true),
        .init(testDescription: "有選取範圍時，刪掉整段選取", markedText: "ni hao", selectedLocation: 2, selectedLength: 4,
              expectedText: "ni", expectedLocation: 2, expectedComposing: true),
        .init(testDescription: "刪除不會拆開代理對（emoji）", markedText: "a😀", selectedLocation: 3, selectedLength: 0,
              expectedText: "a", expectedLocation: 1, expectedComposing: true),
        .init(testDescription: "刪除不會拆開組合字元", markedText: "e\u{301}", selectedLocation: 2, selectedLength: 0,
              expectedText: "", expectedLocation: 0, expectedComposing: false),
    ]

    @Test("組字中退格只修改組字，結果對應到新的組字狀態", arguments: deleteScenarios)
    func deleteBackward(scenario: DeleteScenario) {
        let composition = TerminalCompositionDomain(
            markedText: scenario.markedText,
            selectedLocation: scenario.selectedLocation,
            selectedLength: scenario.selectedLength
        )

        let edited = composition.deletingBackward()

        #expect(edited.markedText == scenario.expectedText)
        #expect(edited.selectedLocation == scenario.expectedLocation)
        #expect(edited.selectedLength == 0)
        #expect(edited.isComposing == scenario.expectedComposing)
    }

    struct SelectionScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let markedText: String
        let selectedLocation: Int
        let selectedLength: Int
        let expectedLocation: Int
        let expectedLength: Int
    }

    static let selectionScenarios: [SelectionScenario] = [
        .init(testDescription: "超出結尾的游標收回到結尾", markedText: "ㄋㄧ", selectedLocation: 9, selectedLength: 0,
              expectedLocation: 2, expectedLength: 0),
        .init(testDescription: "負的游標收回到開頭", markedText: "ㄋㄧ", selectedLocation: -3, selectedLength: 0,
              expectedLocation: 0, expectedLength: 0),
        .init(testDescription: "超出結尾的選取長度被截斷", markedText: "ㄋㄧ", selectedLocation: 1, selectedLength: 5,
              expectedLocation: 1, expectedLength: 1),
        .init(testDescription: "落在代理對中間的游標退回字元開頭", markedText: "😀", selectedLocation: 1, selectedLength: 0,
              expectedLocation: 0, expectedLength: 0),
        .init(testDescription: "切到代理對一半的選取擴大成整個字元", markedText: "a😀", selectedLocation: 2, selectedLength: 1,
              expectedLocation: 1, expectedLength: 2),
    ]

    @Test("建立時，選取範圍被收進組字並對齊完整字元", arguments: selectionScenarios)
    func normalizeSelection(scenario: SelectionScenario) {
        let composition = TerminalCompositionDomain(
            markedText: scenario.markedText,
            selectedLocation: scenario.selectedLocation,
            selectedLength: scenario.selectedLength
        )

        #expect(composition.selectedLocation == scenario.expectedLocation)
        #expect(composition.selectedLength == scenario.expectedLength)
    }

    @Test("沒有組字內容時，不算在組字中")
    func emptyIsNotComposing() {
        #expect(TerminalCompositionDomain(markedText: "", selectedLocation: 0).isComposing == false)
    }
}
