import Foundation

struct StartAgentRequestWire: Encodable {
    let projectId: String
    let name: String
    let workingDirectory: String
    let command: String
    let permissionLevel: String
    let board: String
}
