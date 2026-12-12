import Foundation
import Testing
import CajexDomain

@Suite("DaemonTransportPolicyDomain")
struct DaemonTransportPolicyDomainTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let rawEndpoint: String
        let allowsSystemNetworkRoute: Bool
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "https 的 MagicDNS 位址：TLS 保護，可走系統網路", rawEndpoint: "https://mac.tail1234.ts.net:41643", allowsSystemNetworkRoute: true),
        .init(testDescription: "http 的 Tailscale IP：可能是 CGNAT 上的陌生人，拒絕", rawEndpoint: "http://100.101.102.103:41643", allowsSystemNetworkRoute: false),
        .init(testDescription: "未帶 scheme 的 Tailscale IP（預設 http）：拒絕", rawEndpoint: "100.101.102.103", allowsSystemNetworkRoute: false),
        .init(testDescription: "http 的 MagicDNS 位址：拒絕", rawEndpoint: "http://mac.tail1234.ts.net:41643", allowsSystemNetworkRoute: false),
    ]

    @Test("未經 tailnet 時，只有 TLS 端點可走系統網路", arguments: scenarios)
    func authorizesSystemNetworkRoute(scenario: Scenario) throws {
        let policy = DaemonTransportPolicyDomain(endpoint: try DaemonEndpointVo(rawInput: scenario.rawEndpoint))

        if scenario.allowsSystemNetworkRoute {
            try policy.authorizeSystemNetworkRoute()
        } else {
            #expect {
                try policy.authorizeSystemNetworkRoute()
            } throws: { error in
                guard case DomainError.insecureTransportRefused = error else { return false }
                return true
            }
        }
    }

    @Test("拒絕時提供繁體中文的使用者訊息")
    func refusalHasUserMessage() throws {
        let policy = DaemonTransportPolicyDomain(endpoint: try DaemonEndpointVo(rawInput: "http://100.101.102.103:41643"))
        do {
            try policy.authorizeSystemNetworkRoute()
            Issue.record("預期拒絕明文連線")
        } catch let error as DomainError {
            #expect(error.userMessage.contains("已拒絕在 Tailscale 網路之外以明文連線"))
        }
    }
}
