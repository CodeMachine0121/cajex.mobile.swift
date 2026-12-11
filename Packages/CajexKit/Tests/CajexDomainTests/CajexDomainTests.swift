import Foundation
import Testing
import CajexDomain

@Suite("CajexDomain Tests")
struct CajexDomainTests {
    @Test("DaemonEndpointVo normalizes Tailscale IP, MagicDNS hostname, and full URL", arguments: [
        ("100.64.0.12", "http://100.64.0.12:41643", "100.64.0.12"),
        ("cajex.tailnet.ts.net", "http://cajex.tailnet.ts.net:41643", "cajex.tailnet.ts.net"),
        ("https://cajex.tailnet.ts.net/", "https://cajex.tailnet.ts.net", "cajex.tailnet.ts.net"),
        ("cajex.tailnet.ts.net:9443", "http://cajex.tailnet.ts.net:9443", "cajex.tailnet.ts.net"),
    ])
    func endpointNormalization(input: String, expectedURL: String, expectedHost: String) throws {
        let endpoint = try DaemonEndpointVo(rawInput: input)
        #expect(endpoint.baseURL.absoluteString == expectedURL)
        #expect(endpoint.host == expectedHost)
    }

    @Test("DaemonEndpointVo rejects empty or malformed input")
    func endpointValidationRejectsEmpty() {
        #expect(throws: DomainError.self) {
            _ = try DaemonEndpointVo(rawInput: "   ")
        }
    }

    @Test("PairingPayloadDomain parses QR URI and normalizes manual codes")
    func pairingPayloadParsing() throws {
        let fromQR = try PairingPayloadDomain(
            qrURIString: "cajex://pair?endpoint=http%3A%2F%2F100.64.0.12%3A41643&code=abcd-efgh"
        )
        #expect(fromQR.endpoint.baseURL.absoluteString == "http://100.64.0.12:41643")
        #expect(fromQR.normalizedCode == "ABCD-EFGH")

        let manual = try PairingPayloadDomain(endpointRaw: "100.64.0.12", codeRaw: "  abcd efgh ")
        #expect(manual.normalizedCode == "ABCD-EFGH")
    }

    @Test("DeviceCredentialDomain detects proactive expiry and refresh eligibility")
    func credentialExpiryRules() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let fresh = DeviceCredential(
            endpointURLString: "http://100.64.0.12:41643",
            deviceId: "dev-1",
            deviceName: "iPhone",
            devicePlatform: "ios",
            accessToken: "cjx_at_1",
            accessTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 600) * 1000),
            refreshToken: "cjx_rt_1",
            refreshTokenExpiresAtUnixMilli: Int64((now.timeIntervalSince1970 + 86400) * 1000),
            pairedAtUnixMilli: Int64(now.timeIntervalSince1970 * 1000)
        )
        #expect(fresh.toDomain().isAccessTokenUsable(at: now))
        #expect(fresh.toDomain().isRefreshTokenUsable(at: now))

        // Within 120s skew window -> access token triggers proactive refresh.
        #expect(!fresh.toDomain().isAccessTokenUsable(at: now.addingTimeInterval(500)))
        #expect(fresh.toDomain().isRefreshTokenUsable(at: now.addingTimeInterval(500)))
    }

    @Test("AgentSessionDomain bounds output ring buffer and resets on reconnect")
    func agentSessionBufferBounds() {
        var session = AgentSessionDomain(maxCharacters: 1_024)
        session.append(chunk: String(repeating: "A", count: 800))
        session.append(chunk: String(repeating: "B", count: 600))
        #expect(session.outputText.count == 1_024)
        #expect(session.outputText.hasSuffix(String(repeating: "B", count: 600)))

        session.resetForReconnect()
        #expect(session.outputText.isEmpty)
    }

    @Test("NonIdempotentGuardDomain prevents concurrent duplicate execution")
    func nonIdempotentGuardPreventsDuplicates() throws {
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
