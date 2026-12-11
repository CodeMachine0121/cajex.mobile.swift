import Foundation

/// Bounded output buffer and status rules for viewing an Agent's focused output on mobile.
public struct AgentSessionDomain: Equatable, Sendable {
    public private(set) var outputText: String
    private let maxCharacters: Int

    public init(initialOutput: String = "", maxCharacters: Int = 32_000) {
        self.maxCharacters = max(1_024, maxCharacters)
        self.outputText = ""
        append(chunk: initialOutput)
    }

    public mutating func append(chunk: String) {
        guard !chunk.isEmpty else { return }
        outputText.append(chunk)
        if outputText.count > maxCharacters {
            let overflow = outputText.count - maxCharacters
            let dropIndex = outputText.index(outputText.startIndex, offsetBy: overflow)
            outputText = String(outputText[dropIndex...])
        }
    }

    public mutating func resetForReconnect() {
        outputText = ""
    }
}
