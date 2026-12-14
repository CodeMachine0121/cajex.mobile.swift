import Foundation
import CajexDomain

struct CloseBoardWire: Decodable {
    let stoppedAgentIds: [String]?

    func toDto() -> CloseBoardResultDto {
        CloseBoardResultDto(stoppedAgentIds: stoppedAgentIds ?? [])
    }
}
