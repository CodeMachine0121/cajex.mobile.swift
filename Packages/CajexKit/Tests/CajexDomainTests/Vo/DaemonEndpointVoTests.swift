import Testing
import CajexDomain

@Suite("DaemonEndpointVo")
struct DaemonEndpointVoTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let input: String
        let expectedURL: String
        let expectedHost: String
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "Tailscale IP 補上預設埠", input: "100.64.0.12", expectedURL: "http://100.64.0.12:41643", expectedHost: "100.64.0.12"),
        .init(testDescription: "MagicDNS 名稱補上預設埠", input: "cajex.tailnet.ts.net", expectedURL: "http://cajex.tailnet.ts.net:41643", expectedHost: "cajex.tailnet.ts.net"),
        .init(testDescription: "完整 URL 去除結尾斜線", input: "https://cajex.tailnet.ts.net/", expectedURL: "https://cajex.tailnet.ts.net", expectedHost: "cajex.tailnet.ts.net"),
        .init(testDescription: "自訂埠號保留", input: "cajex.tailnet.ts.net:9443", expectedURL: "http://cajex.tailnet.ts.net:9443", expectedHost: "cajex.tailnet.ts.net"),
    ]

    @Test("各種位址輸入皆正規化為 Daemon URL", arguments: scenarios)
    func normalization(scenario: Scenario) throws {
        let endpoint = try DaemonEndpointVo(rawInput: scenario.input)
        #expect(endpoint.baseURL.absoluteString == scenario.expectedURL)
        #expect(endpoint.host == scenario.expectedHost)
    }

    @Test("空白輸入應被拒絕")
    func rejectsEmptyInput() {
        #expect(throws: DomainError.self) {
            _ = try DaemonEndpointVo(rawInput: "   ")
        }
    }

    @Test("誤填 Tailscale 登入網址（login.tailscale.com）時應拒絕並給出繁體中文提示",
          arguments: [
              "https://login.tailscale.com/a/abc123",
              "login.tailscale.com",
              "http://LOGIN.TAILSCALE.COM:443",
              "https://sub.login.tailscale.com/auth",
          ])
    func rejectsTailscaleLoginURL(input: String) {
        do {
            _ = try DaemonEndpointVo(rawInput: input)
            Issue.record("預期應拒絕 \(input)")
        } catch let error as DomainError {
            guard case .invalidEndpoint(let detail) = error else {
                Issue.record("預期 invalidEndpoint，實際為 \(error)")
                return
            }
            #expect(detail.contains("login.tailscale.com"))
            #expect(detail.contains("Tailscale 登入網址"))
        } catch {
            Issue.record("預期 DomainError，實際為 \(error)")
        }
    }
}
