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
        .init(testDescription: "CGNAT 下界 100.64.0.0 可接受", input: "100.64.0.0", expectedURL: "http://100.64.0.0:41643", expectedHost: "100.64.0.0"),
        .init(testDescription: "CGNAT 上界 100.127.255.255 可接受", input: "100.127.255.255", expectedURL: "http://100.127.255.255:41643", expectedHost: "100.127.255.255"),
        .init(testDescription: "http 完整 URL 帶埠號", input: "http://100.100.1.2:8080", expectedURL: "http://100.100.1.2:8080", expectedHost: "100.100.1.2"),
        .init(testDescription: "https 完整 URL 帶埠號", input: "https://100.100.1.2:8443", expectedURL: "https://100.100.1.2:8443", expectedHost: "100.100.1.2"),
        .init(testDescription: "scheme 大寫也接受", input: "HTTPS://cajex.tailnet.ts.net", expectedURL: "https://cajex.tailnet.ts.net", expectedHost: "cajex.tailnet.ts.net"),
        .init(testDescription: "最短的 ts.net 名稱", input: "foo.ts.net", expectedURL: "http://foo.ts.net:41643", expectedHost: "foo.ts.net"),
        .init(testDescription: "MagicDNS 名稱大小寫不拘", input: "Mac-Mini.Tailnet.TS.NET", expectedURL: "http://Mac-Mini.Tailnet.TS.NET:41643", expectedHost: "Mac-Mini.Tailnet.TS.NET"),
        .init(testDescription: "MagicDNS 名稱結尾帶點（FQDN）", input: "http://cajex.tailnet.ts.net.:41643", expectedURL: "http://cajex.tailnet.ts.net.:41643", expectedHost: "cajex.tailnet.ts.net."),
        .init(testDescription: "Tailscale IPv6 帶中括號與埠號", input: "http://[fd7a:115c:a1e0::1]:41643", expectedURL: "http://[fd7a:115c:a1e0::1]:41643", expectedHost: "[fd7a:115c:a1e0::1]"),
        .init(testDescription: "Tailscale IPv6 只有中括號時補預設埠", input: "[fd7a:115c:a1e0:ab12:4843:cd96:6258:b240]", expectedURL: "http://[fd7a:115c:a1e0:ab12:4843:cd96:6258:b240]:41643", expectedHost: "[fd7a:115c:a1e0:ab12:4843:cd96:6258:b240]"),
        .init(testDescription: "Tailscale IPv6 未加中括號時自動補上", input: "FD7A:115C:A1E0::53", expectedURL: "http://[FD7A:115C:A1E0::53]:41643", expectedHost: "[FD7A:115C:A1E0::53]"),
    ]

    struct RejectScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let input: String
        /// Text the rejection message must contain so the user knows what to do.
        let expectedHint: String
    }

    static let outsideTailnetHint = "100.x.x.x 位址或 *.ts.net 名稱"

    static let rejectScenarios: [RejectScenario] = [
        .init(testDescription: "CGNAT 下界之前 100.63.255.255", input: "100.63.255.255", expectedHint: outsideTailnetHint),
        .init(testDescription: "CGNAT 上界之後 100.128.0.0", input: "100.128.0.0", expectedHint: outsideTailnetHint),
        .init(testDescription: "公網 IP", input: "https://8.8.8.8:443", expectedHint: outsideTailnetHint),
        .init(testDescription: "家用區網 192.168.x", input: "192.168.1.10:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "私有網段 10.x", input: "http://10.0.0.5:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "localhost", input: "localhost:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "loopback 127.0.0.1", input: "127.0.0.1", expectedHint: outsideTailnetHint),
        .init(testDescription: "其他網域", input: "https://evil.example.com", expectedHint: outsideTailnetHint),
        .init(testDescription: "ts.net 只出現在開頭", input: "ts.net.evil.com", expectedHint: outsideTailnetHint),
        .init(testDescription: "結尾像 ts.net 但少了點", input: "evilts.net", expectedHint: outsideTailnetHint),
        .init(testDescription: "ts.net 本身不是主機", input: "ts.net", expectedHint: outsideTailnetHint),
        .init(testDescription: "ts.net 前面是空標籤", input: "http://foo..ts.net:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "結尾兩個點", input: "http://foo.ts.net..:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "八進位寫法（前導零）偽裝 CGNAT", input: "100.064.0.1", expectedHint: outsideTailnetHint),
        .init(testDescription: "十六進位寫法", input: "0x64.64.0.1", expectedHint: outsideTailnetHint),
        .init(testDescription: "以 tailnet IP 當子網域", input: "100.64.0.1.evil.com", expectedHint: outsideTailnetHint),
        .init(testDescription: "IPv6 不在 Tailscale ULA 範圍", input: "http://[fd7a:115c:a1e1::1]:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "IPv6 loopback", input: "[::1]", expectedHint: outsideTailnetHint),
        .init(testDescription: "公網 IPv6", input: "http://[2001:4860:4860::8888]:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "IPv6 帶 zone id", input: "http://[fd7a:115c:a1e0::1%25en0]:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "IPv4 對映 IPv6", input: "http://[::ffff:100.64.0.1]:41643", expectedHint: outsideTailnetHint),
        .init(testDescription: "帳號資訊偽裝主機（真主機為 evil.com）", input: "http://100.64.0.1@evil.com", expectedHint: "「@」前的帳號資訊"),
        .init(testDescription: "帳號資訊夾帶（主機雖在 tailnet）", input: "http://evil.com@100.64.0.1:41643", expectedHint: "「@」前的帳號資訊"),
        .init(testDescription: "帳號密碼夾帶 ts.net", input: "https://user:pass@cajex.tailnet.ts.net", expectedHint: "「@」前的帳號資訊"),
        .init(testDescription: "埠號超出範圍", input: "http://100.64.0.1:99999", expectedHint: "埠號"),
        .init(testDescription: "埠號 0", input: "100.64.0.1:0", expectedHint: "埠號"),
    ]

    @Test("tailnet 外或偽裝的位址會被拒絕，並告訴使用者該填什麼", arguments: rejectScenarios)
    func rejectsOutsideTailnet(scenario: RejectScenario) {
        do {
            let endpoint = try DaemonEndpointVo(rawInput: scenario.input)
            Issue.record("預期應拒絕，實際接受為 \(endpoint.baseURL.absoluteString)")
        } catch let error as DomainError {
            guard case .invalidEndpoint(let detail) = error else {
                Issue.record("預期 invalidEndpoint，實際為 \(error)")
                return
            }
            #expect(detail.contains(scenario.expectedHint))
        } catch {
            Issue.record("預期 DomainError，實際為 \(error)")
        }
    }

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
