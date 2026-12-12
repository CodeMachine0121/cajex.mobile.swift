import Testing
import CajexDomain

@Suite("AgentListFilterVo")
struct AgentListFilterVoTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let status: AgentStatusVo
        let expectedEnded: Bool
        let expectedFilters: Set<AgentListFilterVo>
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "啟動中：進行中，列在全部與執行中", status: .starting, expectedEnded: false, expectedFilters: [.all, .running]),
        .init(testDescription: "執行中：進行中，列在全部與執行中", status: .running, expectedEnded: false, expectedFilters: [.all, .running]),
        .init(testDescription: "排隊中：進行中，列在全部與排隊中", status: .queued, expectedEnded: false, expectedFilters: [.all, .queued]),
        .init(testDescription: "已凍結：進行中，列在全部與排隊中", status: .frozen, expectedEnded: false, expectedFilters: [.all, .queued]),
        .init(testDescription: "未知：不隱藏，只列在全部", status: .unknown, expectedEnded: false, expectedFilters: [.all]),
        .init(testDescription: "已結束：不列在任何篩選，只放在已結束區", status: .exited, expectedEnded: true, expectedFilters: []),
    ]

    @Test("篩選只涵蓋進行中的 Agent，已結束的一律排除", arguments: scenarios)
    func filters(scenario: Scenario) {
        #expect(scenario.status.isEnded == scenario.expectedEnded)
        let matched = Set(AgentListFilterVo.allCases.filter { $0.includes(scenario.status) })
        #expect(matched == scenario.expectedFilters)
    }
}
