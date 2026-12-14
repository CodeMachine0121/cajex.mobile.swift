import Testing
import CajexDomain

@Suite("StartAgentDomain")
struct StartAgentDomainTests {
    private let project = ProjectDto(
        projectId: "proj-1",
        name: "Cajex",
        rootPath: "/Users/james/workspace/Cajex",
        isOpen: true,
        currentBranch: "main"
    )

    @Test("初始預設值組合必須合法且預設使用專案根目錄")
    func defaultConfigurationIsValid() {
        let domain = StartAgentDomain(project: project, board: "work")

        #expect(domain.program == .claudeCode)
        #expect(domain.permissionLevel == .approveEdits)
        #expect(domain.capability.supports(domain.permissionLevel))
        #expect(domain.canSubmit)
        #expect(domain.resolvedWorkingDirectory == "/Users/james/workspace/Cajex")

        let input = domain.toInputDto()
        #expect(input == StartAgentInputDto(
            projectId: "proj-1",
            name: "mobile-agent",
            workingDirectory: "/Users/james/workspace/Cajex",
            program: "claude-code",
            permissionLevel: "approve_edits",
            board: "work"
        ))
    }

    struct WorkingDirectoryScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let rawInput: String
        let expectedWorkingDirectory: String
    }

    static let workingDirectoryScenarios: [WorkingDirectoryScenario] = [
        .init(testDescription: "留空時 fallback 至專案根目錄", rawInput: "", expectedWorkingDirectory: "/Users/james/workspace/Cajex"),
        .init(testDescription: "僅輸入空白與換行時 fallback 至專案根目錄", rawInput: "  \t\n  ", expectedWorkingDirectory: "/Users/james/workspace/Cajex"),
        .init(testDescription: "輸入自訂路徑時保留原路徑", rawInput: "/Users/james/workspace/Cajex/.worktrees/fix", expectedWorkingDirectory: "/Users/james/workspace/Cajex/.worktrees/fix"),
        .init(testDescription: "輸入帶前後空白的自訂路徑時應 trim", rawInput: "  /tmp/custom-dir \n", expectedWorkingDirectory: "/tmp/custom-dir"),
    ]

    @Test("工作目錄解析：留空自動帶入專案根目錄，有輸入則送出 trim 後自訂路徑", arguments: workingDirectoryScenarios)
    func workingDirectoryResolution(scenario: WorkingDirectoryScenario) {
        let domain = StartAgentDomain(project: project)
            .updatingWorkingDirectory(scenario.rawInput)

        #expect(domain.resolvedWorkingDirectory == scenario.expectedWorkingDirectory)
        #expect(domain.toInputDto().workingDirectory == scenario.expectedWorkingDirectory)
    }

    struct ProgramSwitchScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let initialProgram: AgentProgramVo
        let initialPermission: AgentPermissionLevelVo
        let nextProgram: AgentProgramVo
        let expectedPermission: AgentPermissionLevelVo
    }

    static let programSwitchScenarios: [ProgramSwitchScenario] = [
        .init(
            testDescription: "claude-code (auto) 切到 opencode 時，不支援 auto 自動退回預設",
            initialProgram: .claudeCode,
            initialPermission: .auto,
            nextProgram: .opencode,
            expectedPermission: .programDefault
        ),
        .init(
            testDescription: "claude-code (ask_every_time) 切到 junie 時，不支援 ask_every_time 自動退回預設",
            initialProgram: .claudeCode,
            initialPermission: .askEveryTime,
            nextProgram: .junie,
            expectedPermission: .programDefault
        ),
        .init(
            testDescription: "claude-code (auto) 切到 junie 時，不支援 auto 自動退回預設",
            initialProgram: .claudeCode,
            initialPermission: .auto,
            nextProgram: .junie,
            expectedPermission: .programDefault
        ),
        .init(
            testDescription: "claude-code (ask_every_time) 切到 Daemon 預設時，自動退回預設",
            initialProgram: .claudeCode,
            initialPermission: .askEveryTime,
            nextProgram: .daemonDefault,
            expectedPermission: .programDefault
        ),
        .init(
            testDescription: "claude-code (auto) 切到 Daemon 預設時，自動退回預設",
            initialProgram: .claudeCode,
            initialPermission: .auto,
            nextProgram: .daemonDefault,
            expectedPermission: .programDefault
        ),
        .init(
            testDescription: "claude-code (approve_edits) 切到 junie 時，保留相容的 approve_edits",
            initialProgram: .claudeCode,
            initialPermission: .approveEdits,
            nextProgram: .junie,
            expectedPermission: .approveEdits
        ),
        .init(
            testDescription: "claude-code (ask_every_time) 切到 opencode 時，保留相容的 ask_every_time",
            initialProgram: .claudeCode,
            initialPermission: .askEveryTime,
            nextProgram: .opencode,
            expectedPermission: .askEveryTime
        ),
        .init(
            testDescription: "claude-code (auto) 切到 codex 時，保留相容的 auto",
            initialProgram: .claudeCode,
            initialPermission: .auto,
            nextProgram: .codex,
            expectedPermission: .auto
        ),
        .init(
            testDescription: "codex (auto) 切到 antigravity 時，保留相容的 auto",
            initialProgram: .codex,
            initialPermission: .auto,
            nextProgram: .antigravity,
            expectedPermission: .auto
        ),
    ]

    @Test("切換 Agent Program 時，不相容權限等級會自動調整為有效值，相容者保留", arguments: programSwitchScenarios)
    func switchingProgramAdjustsPermissionLevel(scenario: ProgramSwitchScenario) {
        let updated = StartAgentDomain(
            project: project,
            program: scenario.initialProgram,
            permissionLevel: scenario.initialPermission
        ).updatingProgram(scenario.nextProgram)

        #expect(updated.program == scenario.nextProgram)
        #expect(updated.permissionLevel == scenario.expectedPermission)
        #expect(updated.supportedPermissionLevels.contains(updated.permissionLevel))
        #expect(updated.toInputDto().permissionLevel == scenario.expectedPermission.rawValue)
    }

    @Test("建構或直接設定不支援的權限等級時，亦自動正規化為預設值")
    func normalizesInvalidDirectPermissionSelection() {
        let initialized = StartAgentDomain(project: project, program: .junie, permissionLevel: .auto)
        #expect(initialized.permissionLevel == .programDefault)

        let directUpdate = StartAgentDomain(project: project, program: .opencode, permissionLevel: .approveEdits)
            .updatingPermissionLevel(.auto)
        #expect(directUpdate.permissionLevel == .programDefault)
    }

    @Test("Agent 名稱為空白或沒有 Board 時禁止送出，非空白時自動 trim")
    func nameValidationAndTrimming() {
        let blank = StartAgentDomain(project: project, board: "work").updatingName("   ")
        #expect(!blank.canSubmit)

        let withoutBoard = StartAgentDomain(project: project).updatingName("reviewer-1")
        #expect(!withoutBoard.canSubmit)

        let valid = StartAgentDomain(project: project, board: "work").updatingName("  reviewer-1  ")
        #expect(valid.canSubmit)
        #expect(valid.toInputDto().name == "reviewer-1")
    }

    struct PermissionDisplayScenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let rawLevel: String
        let expectedLabel: String
    }

    static let permissionDisplayScenarios: [PermissionDisplayScenario] = [
        .init(testDescription: "空字串顯示為空", rawLevel: "", expectedLabel: ""),
        .init(testDescription: "ask_every_time 轉為一致的人類可讀標籤", rawLevel: "ask_every_time", expectedLabel: "Ask Every Time"),
        .init(testDescription: "approve_edits 轉為一致的人類可讀標籤", rawLevel: "approve_edits", expectedLabel: "Approve Edits"),
        .init(testDescription: "auto 轉為一致的人類可讀標籤", rawLevel: "auto", expectedLabel: "Auto"),
        .init(testDescription: "approve_everything 轉為一致的人類可讀標籤", rawLevel: "approve_everything", expectedLabel: "Approve Everything"),
        .init(testDescription: "未知的新權限等級保留原始值", rawLevel: "future_mode", expectedLabel: "future_mode"),
    ]

    @Test("AgentDto 權限等級顯示標籤與 AgentPermissionLevelVo 一致", arguments: permissionDisplayScenarios)
    func agentDtoPermissionDisplayLabel(scenario: PermissionDisplayScenario) {
        let agent = AgentDto(
            agentId: "a1",
            projectId: "proj-1",
            name: "worker",
            workingDirectory: "/repo",
            program: "claude-code",
            permissionLevel: scenario.rawLevel,
            status: .running
        )

        #expect(agent.permissionLevelDisplayLabel == scenario.expectedLabel)
    }

    @Test("指定 Board 名稱時，會 trim 後帶入 StartAgentInputDto")
    func boardNameIsTrimmedAndPreservedAcrossUpdates() {
        let domain = StartAgentDomain(project: project, board: "  release  ")
            .updatingName("worker")
            .updatingProgram(.codex)
            .updatingPermissionLevel(.auto)
            .updatingWorkingDirectory("/repo/work")

        #expect(domain.board == "release")
        #expect(domain.toInputDto().board == "release")

        let updated = domain.updatingBoard("  search ")
        #expect(updated.toInputDto().board == "search")
    }
}
