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
    let createdAtUnixMilli: ProtoInt64Wire?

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
            createdAtUnixMilli: createdAtUnixMilli?.value ?? 0
        )
    }
}
