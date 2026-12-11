import Foundation
import Testing
import CajexDomain

@Suite("DeviceCredentialDomain")
struct DeviceCredentialDomainTests {
    @Test("Token 距離到期不足緩衝時間時，應主動換發但 Refresh Token 仍可用")
    func proactiveRefreshWindow() {
        let domain = makeCredential(accessTokenValidFor: 600).toDomain()
        #expect(domain.isAccessTokenUsable(at: fixtureNow))
        #expect(!domain.isAccessTokenUsable(at: fixtureNow.addingTimeInterval(500)))
        #expect(domain.isRefreshTokenUsable(at: fixtureNow.addingTimeInterval(500)))
    }

    @Test("Refresh Token 過期後不可再用")
    func refreshTokenExpiry() {
        let domain = makeCredential(refreshTokenValidFor: 100).toDomain()
        #expect(domain.isRefreshTokenUsable(at: fixtureNow))
        #expect(!domain.isRefreshTokenUsable(at: fixtureNow.addingTimeInterval(101)))
    }

    @Test("連線識別碼由裝置與主機位址組成，並可取得顯示用主機名")
    func connectionIdentity() {
        let domain = makeCredential(endpoint: "http://100.64.0.10:41643", deviceId: "dev-9").toDomain()
        #expect(domain.connectionId == "dev-9@http://100.64.0.10:41643")
        #expect(domain.hostDisplayName == "100.64.0.10")
    }

    @Test("轉成清單 DTO 時不外洩 Token")
    func dtoCarriesNoSecrets() {
        let dto = makeCredential(deviceName: "James iPhone").toDomain().toDto(isActive: true)
        #expect(dto.isActive)
        #expect(dto.deviceName == "James iPhone")
        #expect(dto.endpoint == "http://100.64.0.10:41643")
    }
}
