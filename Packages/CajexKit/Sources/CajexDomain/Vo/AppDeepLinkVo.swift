import Foundation

/// Parsed deep-link or notification navigation target entering the iOS app.
public enum AppDeepLinkVo: Equatable, Hashable, Sendable {
    case agent(agentId: String)

    /// Parses URLs of the form `cajex://agent/<id>`, `cajex://agents/<id>`, or `cajex://agent?agent_id=<id>`.
    public init?(url: URL) {
        guard url.scheme?.lowercased() == "cajex" else { return nil }
        let host = url.host?.lowercased() ?? ""
        let pathParts = url.pathComponents.filter { $0 != "/" }

        if host == "agent" || host == "agents" {
            if let pathId = pathParts.first?.trimmingCharacters(in: .whitespacesAndNewlines), !pathId.isEmpty {
                self = .agent(agentId: pathId)
                return
            }
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let queryId = components.queryItems?
                .first(where: { $0.name == "agent_id" || $0.name == "agentId" })?
                .value?
                .trimmingCharacters(in: .whitespacesAndNewlines),
               !queryId.isEmpty
            {
                self = .agent(agentId: queryId)
                return
            }
            return nil
        }

        if host.isEmpty,
           pathParts.count >= 2,
           pathParts[0].lowercased() == "agent" || pathParts[0].lowercased() == "agents"
        {
            let candidate = pathParts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !candidate.isEmpty else { return nil }
            self = .agent(agentId: candidate)
            return
        }

        return nil
    }

    /// Creates a deep link from a notification payload's agent identifier.
    public init?(agentId: String?) {
        guard let trimmed = agentId?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        self = .agent(agentId: trimmed)
    }
}
