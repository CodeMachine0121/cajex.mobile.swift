import Foundation
import CajexDomain

struct AgentWire: Decodable {
    let agentId: String?
    let projectId: String?
    let name: String?
    let workingDirectory: String?
    let program: String?
    let model: String?
    let role: String?
    let permissionLevel: String?
    let status: String?
    let exitCode: Int32?
    let exitReason: String?
    let createdAtUnixMilli: ProtoInt64Wire?
    let boardId: String?
    let boardName: String?

    func toDto() -> AgentDto {
        let mappedStatus: AgentStatusVo
        switch status {
        case "AGENT_STATUS_STARTING": mappedStatus = .starting
        case "AGENT_STATUS_RUNNING": mappedStatus = .running
        case "AGENT_STATUS_EXITED": mappedStatus = .exited
        case "AGENT_STATUS_QUEUED": mappedStatus = .queued
        case "AGENT_STATUS_FROZEN": mappedStatus = .frozen
        default: mappedStatus = .unknown
        }
        let mappedExitReason: AgentExitReasonVo
        switch exitReason {
        case nil, "", "EXIT_REASON_UNSPECIFIED": mappedExitReason = .unspecified
        case "EXIT_REASON_PROCESS_EXITED": mappedExitReason = .processExited
        case "EXIT_REASON_STOPPED": mappedExitReason = .stopped
        case "EXIT_REASON_INTERRUPTED_BY_RESTART": mappedExitReason = .interruptedByRestart
        case "EXIT_REASON_START_FAILED": mappedExitReason = .startFailed
        case "EXIT_REASON_DAEMON_STOPPED": mappedExitReason = .daemonStopped
        default: mappedExitReason = .unknown
        }
        return AgentDto(
            agentId: agentId ?? "",
            projectId: projectId ?? "",
            name: name ?? "",
            workingDirectory: workingDirectory ?? "",
            program: program ?? "",
            model: model ?? "",
            role: role ?? "",
            permissionLevel: permissionLevel ?? "",
            status: mappedStatus,
            exitCode: exitCode,
            exitReason: mappedExitReason,
            createdAtUnixMilli: createdAtUnixMilli?.value ?? 0,
            boardId: boardId ?? "",
            boardName: boardName ?? ""
        )
    }
}
