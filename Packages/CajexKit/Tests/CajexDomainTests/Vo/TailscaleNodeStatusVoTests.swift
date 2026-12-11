import Foundation
import Testing
import CajexDomain

@Suite("TailscaleNodeStatusVo")
struct TailscaleNodeStatusVoTests {
    @Test("需要登入時，應提供登入網址且標示為需登入")
    func needsLoginExposesAuthURL() throws {
        let url = try #require(URL(string: "https://login.tailscale.com/a/abc123"))
        let status = TailscaleNodeStatusVo.needsLogin(authURL: url)
        #expect(status.authURL == url)
        #expect(status.isLoginRequired)
        #expect(!status.isRunning)
    }

    @Test("執行中時，應顯示主機名稱與 Tailscale IP")
    func runningDescribesNode() {
        let status = TailscaleNodeStatusVo.running(tailscaleIPs: ["100.101.102.103"], hostname: "cajex-ios-iphone")
        #expect(status.isRunning)
        #expect(status.authURL == nil)
        #expect(status.detail == "cajex-ios-iphone · 100.101.102.103")
    }

    @Test("失敗狀態顯示原因")
    func failedShowsReason() {
        let status = TailscaleNodeStatusVo.failed("無法啟動")
        #expect(status.detail == "無法啟動")
        #expect(!status.isRunning)
    }
}
