import Testing
import CajexDomain

@Suite("AgentSessionDomain")
struct AgentSessionDomainTests {
    @Test("輸出緩衝超過上限時，只保留最新內容，重連後清空")
    func boundedBuffer() {
        var session = AgentSessionDomain(maxCharacters: 1_024)
        session.append(chunk: String(repeating: "A", count: 800))
        session.append(chunk: String(repeating: "B", count: 600))
        #expect(session.outputText.count == 1_024)
        #expect(session.outputText.hasSuffix(String(repeating: "B", count: 600)))

        session.resetForReconnect()
        #expect(session.outputText.isEmpty)
    }
}
