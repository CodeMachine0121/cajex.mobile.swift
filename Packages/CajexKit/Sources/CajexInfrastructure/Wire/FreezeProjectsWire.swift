import Foundation
import CajexDomain

struct FreezeProjectsWire: Decodable {
    let projectIds: [String]?
    let agentCount: UInt32?

    func toDto() -> ProjectFreezeResultDto {
        ProjectFreezeResultDto(
            projectIds: projectIds ?? [],
            agentCount: agentCount ?? 0
        )
    }
}
