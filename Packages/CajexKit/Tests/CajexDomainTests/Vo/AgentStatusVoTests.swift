import Testing
import CajexDomain

@Suite("AgentStatusVo")
struct AgentStatusVoTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let status: AgentStatusVo
        let expectedLive: Bool
        let expectedAcceptsInput: Bool
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "啟動中：仍存活，可接收輸入", status: .starting, expectedLive: true, expectedAcceptsInput: true),
        .init(testDescription: "執行中：仍存活，可接收輸入", status: .running, expectedLive: true, expectedAcceptsInput: true),
        .init(testDescription: "已凍結：仍存活，輸入在解凍後送達", status: .frozen, expectedLive: true, expectedAcceptsInput: true),
        .init(testDescription: "排隊中：仍存活，但尚無程序可接收輸入", status: .queued, expectedLive: true, expectedAcceptsInput: false),
        .init(testDescription: "已結束：不存活，不可輸入", status: .exited, expectedLive: false, expectedAcceptsInput: false),
        .init(testDescription: "未知：不存活，不可輸入", status: .unknown, expectedLive: false, expectedAcceptsInput: false),
    ]

    @Test("Agent 狀態決定是否存活與是否可接收輸入", arguments: scenarios)
    func liveAndInput(scenario: Scenario) {
        #expect(scenario.status.isLive == scenario.expectedLive)
        #expect(scenario.status.acceptsInput == scenario.expectedAcceptsInput)
    }
}
