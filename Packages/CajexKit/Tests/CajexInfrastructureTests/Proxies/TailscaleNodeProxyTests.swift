import Foundation
import Testing
import CajexDomain
import CajexInfrastructure

@Suite("TailscaleNodeProxy")
struct TailscaleNodeProxyTests {
    private func makeProxy() -> TailscaleNodeProxy {
        TailscaleNodeProxy(
            stateDirectoryURL: FileManager.default.temporaryDirectory.appendingPathComponent("tailscale_state_\(UUID().uuidString)"),
            hostname: "cajex-ios-Test iPhone"
        )
    }

    @Test("macOS 主機測試環境未內嵌 TailscaleKit 時，節點回報失敗且不提供 tailnet 連線")
    func withoutTailscaleKitReportsFailure() async {
        let proxy = makeProxy()

        let status = await proxy.start()

        guard case .failed = status else {
            Issue.record("預期 failed，實際為 \(status)")
            return
        }
        #expect(await proxy.makeSession(requestTimeout: 5, resourceTimeout: 10) == nil)
    }

    @Test("停止後狀態為已停止")
    func stopResetsStatus() async {
        let proxy = makeProxy()
        _ = await proxy.start()

        await proxy.stop()

        #expect(await proxy.currentStatus() == .stopped)
    }

    @Test("節點尚未連上 tailnet 時，同時多次重建只等同啟動：不提供 tailnet 連線，之後仍可正常停止")
    func concurrentRebuildOfNodeThatIsNotRunning() async {
        let proxy = makeProxy()

        async let first = proxy.rebuild()
        async let second = proxy.rebuild()
        let statuses = await [first, second]

        #expect(statuses.allSatisfy { !$0.isRunning })
        #expect(await proxy.makeSession(requestTimeout: 5, resourceTimeout: 10) == nil)
        await proxy.stop()
        #expect(await proxy.currentStatus() == .stopped)
    }
}
