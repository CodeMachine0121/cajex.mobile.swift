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

    struct QRScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let qrURI: String
        let expectedPreview: PairingPreviewDto
    }

    static let acceptedQRCodes: [QRScenario] = [
        .init(testDescription: "Tailscale IPv4",
              qrURI: "cajex://pair?endpoint=http%3A%2F%2F100.100.7.8%3A41643&code=123-456",
              expectedPreview: PairingPreviewDto(host: "100.100.7.8", endpoint: "http://100.100.7.8:41643")),
        .init(testDescription: "MagicDNS 名稱、https",
              qrURI: "cajex://pair?endpoint=https%3A%2F%2Fmac-mini.tailnet.ts.net%3A8443&code=123456",
              expectedPreview: PairingPreviewDto(host: "mac-mini.tailnet.ts.net", endpoint: "https://mac-mini.tailnet.ts.net:8443")),
        .init(testDescription: "Tailscale IPv6",
              qrURI: "cajex://pair?endpoint=http%3A%2F%2F%5Bfd7a%3A115c%3Aa1e0%3A%3A9%5D%3A41643&code=123-456",
              expectedPreview: PairingPreviewDto(host: "[fd7a:115c:a1e0::9]", endpoint: "http://[fd7a:115c:a1e0::9]:41643")),
    ]

    @Test("tailnet 內的 QR 碼可解析，並產生給使用者確認的主機資訊（不含配對碼）", arguments: acceptedQRCodes)
    func previewsAcceptedQRCode(scenario: QRScenario) throws {
        let payload = try PairingPayloadDomain(qrURIString: scenario.qrURI)
        #expect(payload.toPreviewDto() == scenario.expectedPreview)
    }

    @Test("QR 碼指向 tailnet 外的主機時一律拒絕",
          arguments: [
              "cajex://pair?endpoint=https%3A%2F%2Fevil.example.com&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2F203.0.113.5%3A41643&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2F192.168.1.20%3A41643&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2F100.64.0.1%40evil.com&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2Fts.net.evil.com&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2F100.128.0.1%3A41643&code=123-456",
          ])
    func rejectsQRCodeOutsideTailnet(qrURI: String) {
        #expect(throws: DomainError.self) {
            _ = try PairingPayloadDomain(qrURIString: qrURI)
        }
    }

    @Test("手動輸入 tailnet 外的主機時，即使配對碼正確也拒絕")
    func rejectsManualEndpointOutsideTailnet() {
        #expect(throws: DomainError.self) {
            _ = try PairingPayloadDomain(endpointRaw: "192.168.0.8:41643", codeRaw: "123-456")
        }
    }

    @Test("非 cajex://pair 的 QR 內容會被拒絕")
    func rejectsForeignQRURI() {
        #expect(throws: DomainError.self) {
            _ = try PairingPayloadDomain(qrURIString: "https://example.com/pair?code=123456")
        }
    }
}
