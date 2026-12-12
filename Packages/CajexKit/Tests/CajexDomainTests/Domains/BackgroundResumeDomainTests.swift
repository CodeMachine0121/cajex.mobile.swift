import Foundation
import Testing
import CajexDomain

@Suite("BackgroundResumeDomain")
struct BackgroundResumeDomainTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let secondsInBackground: TimeInterval
        let minimumSuspendedDuration: TimeInterval
        let expectedRebuild: Bool
    }

    private let enteredBackgroundAt = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("背景停留時長決定回前景時是否重建 Tailscale 節點", arguments: [
        Scenario(testDescription: "快速切換 App（3 秒）不重建", secondsInBackground: 3, minimumSuspendedDuration: 10, expectedRebuild: false),
        Scenario(testDescription: "差一點到門檻（9.9 秒）不重建", secondsInBackground: 9.9, minimumSuspendedDuration: 10, expectedRebuild: false),
        Scenario(testDescription: "剛好到門檻（10 秒）就重建", secondsInBackground: 10, minimumSuspendedDuration: 10, expectedRebuild: true),
        Scenario(testDescription: "螢幕關閉數分鐘後一定重建", secondsInBackground: 300, minimumSuspendedDuration: 10, expectedRebuild: true),
        Scenario(testDescription: "系統時間往回調時視為短暫停留，不重建", secondsInBackground: -60, minimumSuspendedDuration: 10, expectedRebuild: false),
        Scenario(testDescription: "門檻為負值時視為 0，任何停留都重建", secondsInBackground: 0, minimumSuspendedDuration: -5, expectedRebuild: true),
    ])
    func requiresNodeRebuild(scenario: Scenario) {
        let stay = BackgroundResumeDomain(
            enteredBackgroundAt: enteredBackgroundAt,
            minimumSuspendedDuration: scenario.minimumSuspendedDuration
        )

        let resumedAt = enteredBackgroundAt.addingTimeInterval(scenario.secondsInBackground)

        #expect(stay.requiresNodeRebuild(resumedAt: resumedAt) == scenario.expectedRebuild)
    }

    @Test("未指定門檻時，預設 10 秒")
    func defaultThreshold() {
        let stay = BackgroundResumeDomain(enteredBackgroundAt: enteredBackgroundAt)

        #expect(stay.requiresNodeRebuild(resumedAt: enteredBackgroundAt.addingTimeInterval(9)) == false)
        #expect(stay.requiresNodeRebuild(resumedAt: enteredBackgroundAt.addingTimeInterval(10)) == true)
    }
}
