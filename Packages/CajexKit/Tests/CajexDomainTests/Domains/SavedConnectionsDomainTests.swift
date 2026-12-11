import Testing
import CajexDomain

@Suite("SavedConnectionsDomain")
struct SavedConnectionsDomainTests {
    private let hostA = makeCredential(endpoint: "http://100.64.0.10:41643", deviceId: "dev-a")
    private let hostB = makeCredential(endpoint: "http://100.64.0.20:41643", deviceId: "dev-b")

    @Test("空集合沒有使用中的連線")
    func emptyHasNoActive() {
        let domain = SavedConnections().toDomain()
        #expect(domain.activeCredential == nil)
        #expect(domain.toDto().connections.isEmpty)
    }

    @Test("新增連線並啟用後，成為使用中並記住最後位址")
    func upsertActivates() {
        let domain = SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .upserting(hostB, activate: true)
        #expect(domain.credentials.count == 2)
        #expect(domain.activeCredential == hostB)
        #expect(domain.lastEndpointURLString == "http://100.64.0.20:41643")
    }

    @Test("同一主機重新配對時取代舊連線，且保留清單位置")
    func upsertReplacesSameHost() {
        let repaired = makeCredential(endpoint: "http://100.64.0.10:41643", deviceId: "dev-a2", accessToken: "cjx_at_new")
        let domain = SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .upserting(hostB, activate: false)
            .upserting(repaired, activate: true)
        #expect(domain.credentials.map(\.deviceId) == ["dev-a2", "dev-b"])
        #expect(domain.activeCredential?.accessToken == "cjx_at_new")
    }

    @Test("Token 輪替取代使用中連線時，使用中身分跟著更新")
    func rotationKeepsActive() {
        let rotated = makeCredential(endpoint: "http://100.64.0.10:41643", deviceId: "dev-a", accessToken: "cjx_at_rotated")
        let domain = SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .upserting(hostB, activate: false)
            .upserting(rotated, activate: false)
        #expect(domain.activeCredential?.accessToken == "cjx_at_rotated")
        #expect(domain.lastEndpointURLString == "http://100.64.0.10:41643")
    }

    @Test("切換使用中連線")
    func activating() throws {
        let domain = try SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .upserting(hostB, activate: false)
            .activating(connectionId: hostB.toDomain().connectionId)
        #expect(domain.activeCredential == hostB)
        #expect(domain.toDto().connections.filter(\.isActive).count == 1)
    }

    @Test("切換不存在的連線會拋出 notFound")
    func activatingUnknown() {
        let domain = SavedConnections(credentials: [hostA]).toDomain()
        #expect(throws: DomainError.self) {
            _ = try domain.activating(connectionId: "missing")
        }
    }

    @Test("刪除使用中連線後，改由剩餘的第一筆接手")
    func removingActiveFallsBack() {
        let domain = SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .upserting(hostB, activate: true)
            .removing(connectionId: hostB.toDomain().connectionId)
        #expect(domain.credentials == [hostA])
        #expect(domain.activeCredential == hostA)
    }

    @Test("刪除最後一筆連線後，不再有使用中連線但仍記得最後位址")
    func removingLast() {
        let domain = SavedConnections().toDomain()
            .upserting(hostA, activate: true)
            .removing(connectionId: hostA.toDomain().connectionId)
        #expect(domain.activeCredential == nil)
        #expect(domain.lastEndpointURLString == "http://100.64.0.10:41643")
    }

    @Test("儲存內容指向不存在的連線時，自動修正為第一筆")
    func normalizesDanglingActiveId() {
        let domain = SavedConnections(credentials: [hostA, hostB], activeConnectionId: "ghost").toDomain()
        #expect(domain.activeCredential == hostA)
    }
}
