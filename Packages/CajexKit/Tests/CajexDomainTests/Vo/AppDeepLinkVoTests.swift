import Foundation
import Testing
import CajexDomain

@Suite("AppDeepLinkVo")
struct AppDeepLinkVoTests {
    struct URLScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let rawURL: String
        let expected: AppDeepLinkVo?
    }

    static let urlScenarios: [URLScenario] = [
        .init(testDescription: "cajex://agent/<id> 解析為指定 Agent", rawURL: "cajex://agent/ag-42", expected: .agent(agentId: "ag-42")),
        .init(testDescription: "cajex://agents/<id> 解析為指定 Agent", rawURL: "cajex://agents/ag-99", expected: .agent(agentId: "ag-99")),
        .init(testDescription: "cajex://agent?agent_id=<id> 解析為指定 Agent", rawURL: "cajex://agent?agent_id=ag-7", expected: .agent(agentId: "ag-7")),
        .init(testDescription: "cajex://agent?agentId=<id> 解析為指定 Agent", rawURL: "cajex://agent?agentId=ag-8", expected: .agent(agentId: "ag-8")),
        .init(testDescription: "cajex:///agent/<id> 解析為指定 Agent", rawURL: "cajex:///agent/ag-12", expected: .agent(agentId: "ag-12")),
        .init(testDescription: "非 cajex scheme 應忽略", rawURL: "https://example.com/agent/ag-1", expected: nil),
        .init(testDescription: "配對 URL 不是 Agent 深層連結", rawURL: "cajex://pair?endpoint=http://100.64.0.1&code=123", expected: nil),
        .init(testDescription: "缺少 Agent ID 應忽略", rawURL: "cajex://agent/", expected: nil),
    ]

    @Test("深層連結 URL 解析為目標 Agent", arguments: urlScenarios)
    func parsesURL(scenario: URLScenario) throws {
        let url = try #require(URL(string: scenario.rawURL))
        #expect(AppDeepLinkVo(url: url) == scenario.expected)
    }

    @Test("通知附帶的 agentId 經 trim 後解析，空白則忽略")
    func parsesNotificationAgentId() {
        #expect(AppDeepLinkVo(agentId: "  ag-15  ") == .agent(agentId: "ag-15"))
        #expect(AppDeepLinkVo(agentId: "   ") == nil)
        #expect(AppDeepLinkVo(agentId: nil) == nil)
    }
}
