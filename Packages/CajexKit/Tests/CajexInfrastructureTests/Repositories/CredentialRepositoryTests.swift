import Foundation
import Testing
import CajexDomain
import CajexInfrastructure

@Suite("CredentialRepository")
struct CredentialRepositoryTests {
    private func makeCredential(deviceId: String, accessToken: String) -> DeviceCredential {
        DeviceCredential(
            endpointURLString: "http://100.64.0.10:41643",
            deviceId: deviceId,
            deviceName: "iPhone",
            devicePlatform: "ios",
            accessToken: accessToken,
            accessTokenExpiresAtUnixMilli: 1_700_003_600_000,
            refreshToken: "cjx_rt",
            refreshTokenExpiresAtUnixMilli: 1_700_086_400_000,
            pairedAtUnixMilli: 1_700_000_000_000
        )
    }

    private func makeRepository() -> CredentialRepository {
        CredentialRepository(service: "dev.cajex.mobile.tests.\(UUID().uuidString)", account: "saved-connections")
    }

    @Test("尚未儲存時，讀取得到空的連線集合")
    func loadsEmptyWhenNothingStored() throws {
        let repository = makeRepository()
        #expect(try repository.load() == SavedConnections())
    }

    @Test("多筆連線寫入 Keychain 後可完整讀回，覆寫時以最新內容為準")
    func roundTripAndOverwrite() throws {
        let repository = makeRepository()
        defer { try? repository.clear() }  // 測試收尾清理，失敗不影響驗證結果

        let first = SavedConnections(
            credentials: [makeCredential(deviceId: "dev-a", accessToken: "at-1")],
            activeConnectionId: "dev-a@http://100.64.0.10:41643",
            lastEndpointURLString: "http://100.64.0.10:41643"
        )
        try repository.save(first)
        #expect(try repository.load() == first)

        let second = SavedConnections(
            credentials: [
                makeCredential(deviceId: "dev-a", accessToken: "at-2"),
                makeCredential(deviceId: "dev-b", accessToken: "at-3"),
            ],
            activeConnectionId: "dev-b@http://100.64.0.10:41643",
            lastEndpointURLString: "http://100.64.0.10:41643"
        )
        try repository.save(second)
        #expect(try repository.load() == second)
    }

    @Test("清除後讀取回到空集合")
    func clearRemovesEverything() throws {
        let repository = makeRepository()
        try repository.save(SavedConnections(credentials: [makeCredential(deviceId: "dev-a", accessToken: "at-1")]))

        try repository.clear()

        #expect(try repository.load() == SavedConnections())
    }
}
