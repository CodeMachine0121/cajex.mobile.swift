import Foundation

public struct SendAgentInputDto: Equatable, Sendable {
    public let agentId: String
    public let text: String
    public let appendNewline: Bool

    public init(agentId: String, text: String, appendNewline: Bool = true) {
        self.agentId = agentId
        self.text = text
        self.appendNewline = appendNewline
    }

    public func encodedPayload() -> Data {
        let payload = appendNewline ? (text + "\r") : text
        return Data(payload.utf8)
    }
}
