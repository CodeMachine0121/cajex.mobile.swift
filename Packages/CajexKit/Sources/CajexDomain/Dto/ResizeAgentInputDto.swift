import Foundation

public struct ResizeAgentInputDto: Equatable, Sendable {
    public let agentId: String
    public let size: TerminalSizeVo

    public init(agentId: String, size: TerminalSizeVo) {
        self.agentId = agentId
        self.size = size
    }
}
