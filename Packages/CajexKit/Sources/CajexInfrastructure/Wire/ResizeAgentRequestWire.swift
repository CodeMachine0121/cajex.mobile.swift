import Foundation

struct ResizeAgentRequestWire: Encodable {
    let agentId: String
    let size: TerminalSizeWire
}
