import Testing
import CajexDomain

@Suite("AgentProgramCapabilityDomain")
struct AgentProgramCapabilityDomainTests {
    struct SupportMatrixScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let program: AgentProgramVo
        let expectedLevels: [AgentPermissionLevelVo]
    }

    static let supportMatrixScenarios: [SupportMatrixScenario] = [
        .init(
            testDescription: "claude-code 支援完整四個權限等級與預設選項",
            program: .claudeCode,
            expectedLevels: [.programDefault, .askEveryTime, .approveEdits, .auto, .approveEverything]
        ),
        .init(
            testDescription: "codex 支援完整四個權限等級與預設選項",
            program: .codex,
            expectedLevels: [.programDefault, .askEveryTime, .approveEdits, .auto, .approveEverything]
        ),
        .init(
            testDescription: "antigravity 支援完整四個權限等級與預設選項",
            program: .antigravity,
            expectedLevels: [.programDefault, .askEveryTime, .approveEdits, .auto, .approveEverything]
        ),
        .init(
            testDescription: "opencode 不支援 auto，其餘皆支援",
            program: .opencode,
            expectedLevels: [.programDefault, .askEveryTime, .approveEdits, .approveEverything]
        ),
        .init(
            testDescription: "junie 僅支援 approve_edits 與 approve_everything（不含 ask_every_time 與 auto）",
            program: .junie,
            expectedLevels: [.programDefault, .approveEdits, .approveEverything]
        ),
        .init(
            testDescription: "Daemon 預設 program 僅提供所有 Program 皆支援的安全交集選項",
            program: .daemonDefault,
            expectedLevels: [.programDefault, .approveEdits, .approveEverything]
        ),
    ]

    @Test("各 Agent Program 支援的權限等級必須與 Daemon 能力規則一致", arguments: supportMatrixScenarios)
    func supportedPermissionLevelsPerProgram(scenario: SupportMatrixScenario) {
        let capability = AgentProgramCapabilityDomain(program: scenario.program)

        #expect(capability.supportedPermissionLevels == scenario.expectedLevels)
        for level in scenario.expectedLevels {
            #expect(capability.supports(level))
        }
    }

    struct ResolutionScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let program: AgentProgramVo
        let candidate: AgentPermissionLevelVo
        let expected: AgentPermissionLevelVo
    }

    static let resolutionScenarios: [ResolutionScenario] = [
        .init(testDescription: "opencode 遇到不支援的 auto 時，自動切換為預設", program: .opencode, candidate: .auto, expected: .programDefault),
        .init(testDescription: "opencode 保留支援的 ask_every_time", program: .opencode, candidate: .askEveryTime, expected: .askEveryTime),
        .init(testDescription: "junie 遇到不支援的 ask_every_time 時，自動切換為預設", program: .junie, candidate: .askEveryTime, expected: .programDefault),
        .init(testDescription: "junie 遇到不支援的 auto 時，自動切換為預設", program: .junie, candidate: .auto, expected: .programDefault),
        .init(testDescription: "junie 保留支援的 approve_edits", program: .junie, candidate: .approveEdits, expected: .approveEdits),
        .init(testDescription: "junie 保留支援的 approve_everything", program: .junie, candidate: .approveEverything, expected: .approveEverything),
        .init(testDescription: "Daemon 預設遇到 ask_every_time 時，自動切換為預設", program: .daemonDefault, candidate: .askEveryTime, expected: .programDefault),
        .init(testDescription: "Daemon 預設遇到 auto 時，自動切換為預設", program: .daemonDefault, candidate: .auto, expected: .programDefault),
        .init(testDescription: "Daemon 預設保留 approve_edits", program: .daemonDefault, candidate: .approveEdits, expected: .approveEdits),
        .init(testDescription: "codex 保留 auto", program: .codex, candidate: .auto, expected: .auto),
        .init(testDescription: "antigravity 保留 ask_every_time", program: .antigravity, candidate: .askEveryTime, expected: .askEveryTime),
    ]

    @Test("權限等級解析會在不相容時自動退回有效預設值", arguments: resolutionScenarios)
    func resolvePermissionLevel(scenario: ResolutionScenario) {
        let capability = AgentProgramCapabilityDomain(program: scenario.program)

        #expect(capability.resolvePermissionLevel(scenario.candidate) == scenario.expected)
        #expect(capability.supports(capability.resolvePermissionLevel(scenario.candidate)))
    }

    @Test("原始字串解析會正規化已知不相容等級，並保留未知新等級以維持向前相容")
    func resolveRawPermissionLevel() {
        let junieCapability = AgentProgramCapabilityDomain(rawProgram: "  junie ")
        #expect(junieCapability.program == .junie)
        #expect(junieCapability.resolveRawPermissionLevel(" auto ") == "")
        #expect(junieCapability.resolveRawPermissionLevel("approve_edits") == "approve_edits")
        #expect(junieCapability.resolveRawPermissionLevel(" custom_future_level ") == "custom_future_level")

        let unknownCapability = AgentProgramCapabilityDomain(rawProgram: "unknown-cli")
        #expect(unknownCapability.program == .daemonDefault)
    }
}
