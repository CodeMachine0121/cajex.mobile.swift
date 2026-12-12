import Testing
import CajexDomain

@Suite("TerminalSizeVo")
struct TerminalSizeVoTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let columns: Int
        let rows: Int
        let expectedColumns: Int
        let expectedRows: Int
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "一般尺寸原樣保留", columns: 48, rows: 30, expectedColumns: 48, expectedRows: 30),
        .init(testDescription: "版面尚未配置的 0 尺寸提升為 1", columns: 0, rows: -3, expectedColumns: 1, expectedRows: 1),
        .init(testDescription: "過大的尺寸限制在 1000", columns: 5_000, rows: 1_200, expectedColumns: 1_000, expectedRows: 1_000),
    ]

    @Test("終端機尺寸限制在 1...1000", arguments: scenarios)
    func clamps(scenario: Scenario) {
        let size = TerminalSizeVo(columns: scenario.columns, rows: scenario.rows)

        #expect(size.columns == scenario.expectedColumns)
        #expect(size.rows == scenario.expectedRows)
    }
}
