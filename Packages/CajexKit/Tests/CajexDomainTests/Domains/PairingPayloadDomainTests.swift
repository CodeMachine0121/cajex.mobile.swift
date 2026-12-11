import Testing
import CajexDomain

@Suite("PairingPayloadDomain")
struct PairingPayloadDomainTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let codeInput: String
        let expectedCode: String
    }

    static let acceptedCodes: [Scenario] = [
        .init(testDescription: "6 位數字加連字號", codeInput: "123-456", expectedCode: "123-456"),
        .init(testDescription: "6 位數字無連字號", codeInput: "123456", expectedCode: "123-456"),
        .init(testDescription: "6 位數字含空白", codeInput: " 123 456 ", expectedCode: "123-456"),
        .init(testDescription: "8 碼英數字轉大寫", codeInput: "abcd efgh", expectedCode: "ABCD-EFGH"),
        .init(testDescription: "8 碼含連字號", codeInput: "ABCD-EFGH", expectedCode: "ABCD-EFGH"),
    ]

    @Test("可接受的配對碼會正規化", arguments: acceptedCodes)
    func normalizesAcceptedCodes(scenario: Scenario) throws {
        let payload = try PairingPayloadDomain(endpointRaw: "100.64.0.12", codeRaw: scenario.codeInput)
        #expect(payload.normalizedCode == scenario.expectedCode)
    }

    @Test("格式錯誤的配對碼會被拒絕", arguments: ["", "12345", "1234567", "abcdef", "123-45!"])
    func rejectsInvalidCodes(codeInput: String) {
        #expect(throws: DomainError.self) {
            _ = try PairingPayloadDomain(endpointRaw: "100.64.0.12", codeRaw: codeInput)
        }
    }

    @Test("QR URI 應解析出位址與配對碼")
    func parsesQRURI() throws {
        let payload = try PairingPayloadDomain(
            qrURIString: "cajex://pair?endpoint=http%3A%2F%2F100.64.0.12%3A41643&code=123-456"
        )
        #expect(payload.endpoint.baseURL.absoluteString == "http://100.64.0.12:41643")
        #expect(payload.normalizedCode == "123-456")
    }

    @Test("非 cajex://pair 的 QR 內容會被拒絕")
    func rejectsForeignQRURI() {
        #expect(throws: DomainError.self) {
            _ = try PairingPayloadDomain(qrURIString: "https://example.com/pair?code=123456")
        }
    }
}
