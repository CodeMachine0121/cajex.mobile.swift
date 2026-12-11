import Testing
import CajexDomain

@Suite("NonIdempotentGuardDomain")
struct NonIdempotentGuardDomainTests {
    @Test("同一操作進行中時，重複送出會被攔截；完成後可再次執行")
    func blocksConcurrentDuplicates() throws {
        var guardDomain = NonIdempotentGuardDomain()
        try guardDomain.begin(operationKey: "send-input:agent-1", label: "送出輸入")
        #expect(guardDomain.isInFlight(operationKey: "send-input:agent-1"))

        #expect(throws: DomainError.duplicateOperationInFlight("送出輸入")) {
            try guardDomain.begin(operationKey: "send-input:agent-1", label: "送出輸入")
        }

        guardDomain.finish(operationKey: "send-input:agent-1")
        try guardDomain.begin(operationKey: "send-input:agent-1", label: "送出輸入")
    }
}
