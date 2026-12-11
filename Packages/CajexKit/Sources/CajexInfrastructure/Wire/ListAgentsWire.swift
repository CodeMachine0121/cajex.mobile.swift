import Foundation

struct ListAgentsWire: Decodable {
    let agents: [AgentWire]?
    let frozenProjectIds: [String]?
}
