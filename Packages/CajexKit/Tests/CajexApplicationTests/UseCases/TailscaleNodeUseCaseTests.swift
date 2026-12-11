import Foundation
import Testing
import CajexDomain
import CajexApplication

@Suite("TailscaleNodeUseCase")
struct TailscaleNodeUseCaseTests {
    @Test("啟動內嵌節點並回傳需要登入的狀態與登入網址")
    func startReportsLoginRequirement() async throws {
        let loginURL = try #require(URL(string: "https://login.tailscale.com/a/abc"))
        let proxy = MockTailscaleNodeProxy(status: .needsLogin(authURL: loginURL))
        let useCase = TailscaleNodeUseCase(tailscaleNodeProxy: proxy)

        let status = await useCase.start()

        #expect(status.authURL == loginURL)
        #expect(proxy.startCallCount == 1)
    }

    @Test("狀態更新串流先送出目前狀態")
    func statusUpdatesEmitCurrentStatus() async {
        let running = TailscaleNodeStatusVo.running(tailscaleIPs: ["100.100.0.1"], hostname: "cajex-ios")
        let useCase = TailscaleNodeUseCase(tailscaleNodeProxy: MockTailscaleNodeProxy(status: running))

        var received: [TailscaleNodeStatusVo] = []
        for await status in useCase.statusUpdates() {
            received.append(status)
        }

        #expect(received == [running])
    }

    @Test("停止節點會轉交給 Proxy")
    func stopDelegates() async {
        let proxy = MockTailscaleNodeProxy()
        await TailscaleNodeUseCase(tailscaleNodeProxy: proxy).stop()
        #expect(proxy.stopCallCount == 1)
    }
}
