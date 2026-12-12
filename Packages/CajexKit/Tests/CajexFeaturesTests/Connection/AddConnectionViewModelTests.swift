import Foundation
import Testing
import CajexDomain
import CajexApplication
import CajexFeatures

@Suite("AddConnectionViewModel")
@MainActor
struct AddConnectionViewModelTests {
    private let tailnetQR = "cajex://pair?endpoint=http%3A%2F%2F100.100.7.8%3A41643&code=123-456"

    private func makeViewModel(daemon: MockFeatureDaemonProxy) -> AddConnectionViewModel {
        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemon,
            credentialRepository: MockFeatureCredentialRepository(stored: SavedConnections()),
            clockProxy: MockFeatureClockProxy(currentDate: Date(timeIntervalSince1970: 1_700_000_000)),
            tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()
        )
        let connectionViewModel = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: ProjectWorkspaceUseCase(connectionUseCase: connectionUseCase, daemonProxy: daemon),
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: MockFeatureTailscaleNodeProxy()),
            networkPathMonitor: MockFeatureNetworkPathMonitor()
        )
        return AddConnectionViewModel(connectionUseCase: connectionUseCase, connectionViewModel: connectionViewModel)
    }

    @Test("掃到 tailnet 內的 QR 碼時，先顯示主機等使用者確認，還不配對")
    func scannedQRWaitsForConfirmation() {
        let daemon = MockFeatureDaemonProxy()
        let viewModel = makeViewModel(daemon: daemon)

        viewModel.reviewScannedQRCode(tailnetQR)

        #expect(viewModel.pendingQRPairing == PairingPreviewDto(host: "100.100.7.8", endpoint: "http://100.100.7.8:41643"))
        #expect(viewModel.errorMessage == nil)
        #expect(daemon.recorded.pairedEndpoints.isEmpty)
    }

    @Test("使用者取消確認時，清除待確認主機且不配對")
    func cancelDiscardsPendingPairing() async {
        let daemon = MockFeatureDaemonProxy()
        let viewModel = makeViewModel(daemon: daemon)
        viewModel.reviewScannedQRCode(tailnetQR)

        viewModel.cancelQRPairing()
        await viewModel.confirmQRPairing()

        #expect(viewModel.pendingQRPairing == nil)
        #expect(daemon.recorded.pairedEndpoints.isEmpty)
    }

    @Test("使用者確認後，才對畫面上顯示的主機送出配對")
    func confirmPairsWithShownHost() async {
        let daemon = MockFeatureDaemonProxy()
        let viewModel = makeViewModel(daemon: daemon)
        viewModel.reviewScannedQRCode(tailnetQR)

        await viewModel.confirmQRPairing()

        #expect(viewModel.pendingQRPairing == nil)
        #expect(daemon.recorded.pairedEndpoints == ["http://100.100.7.8:41643"])
        #expect(viewModel.errorMessage == DomainError.pairingCodeInvalid.userMessage)
    }

    @Test("QR 碼指向 tailnet 外的主機時，直接顯示錯誤、沒有可確認的主機",
          arguments: [
              "cajex://pair?endpoint=https%3A%2F%2Fevil.example.com&code=123-456",
              "cajex://pair?endpoint=http%3A%2F%2F100.64.0.1%40evil.com&code=123-456",
          ])
    func maliciousQRShowsError(qrURI: String) async {
        let daemon = MockFeatureDaemonProxy()
        let viewModel = makeViewModel(daemon: daemon)

        viewModel.reviewScannedQRCode(qrURI)
        await viewModel.confirmQRPairing()

        #expect(viewModel.pendingQRPairing == nil)
        #expect(viewModel.errorMessage?.contains("Daemon 位址格式無效") == true)
        #expect(daemon.recorded.pairedEndpoints.isEmpty)
    }

    @Test("手動輸入的位址即時提示是否在 tailnet 內",
          arguments: [
              (input: "100.64.0.12:41643", isWarned: false),
              (input: "mac-mini.tailnet.ts.net", isWarned: false),
              (input: "192.168.1.10:41643", isWarned: true),
              (input: "evil.example.com", isWarned: true),
          ])
    func manualEndpointWarning(scenario: (input: String, isWarned: Bool)) {
        let viewModel = makeViewModel(daemon: MockFeatureDaemonProxy())

        viewModel.endpointInput = scenario.input

        #expect((viewModel.endpointWarning != nil) == scenario.isWarned)
    }
}
