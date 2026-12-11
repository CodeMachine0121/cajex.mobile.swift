import Foundation

/// Business rules of the multi-host connection list: add / replace on pairing, switch the active host,
/// remove a host, and keep exactly one valid active connection whenever any connection exists.
public struct SavedConnectionsDomain: Equatable, Sendable {
    public let credentials: [DeviceCredential]
    public let activeConnectionId: String?
    public let lastEndpointURLString: String?

    public init(entity: SavedConnections) {
        self.credentials = entity.credentials
        self.lastEndpointURLString = entity.lastEndpointURLString
        let knownIds = entity.credentials.map { $0.toDomain().connectionId }
        if let requested = entity.activeConnectionId, knownIds.contains(requested) {
            self.activeConnectionId = requested
        } else {
            self.activeConnectionId = knownIds.first
        }
    }

    public var activeCredential: DeviceCredential? {
        guard let activeConnectionId else { return nil }
        return credential(connectionId: activeConnectionId)
    }

    public func credential(connectionId: String) -> DeviceCredential? {
        credentials.first { $0.toDomain().connectionId == connectionId }
    }

    /// Adds a credential, or replaces the existing one for the same host (re-pairing / token rotation).
    /// The new credential becomes active when `activate` is true or when it replaces the active connection.
    public func upserting(_ credential: DeviceCredential, activate: Bool) -> SavedConnectionsDomain {
        let incomingId = credential.toDomain().connectionId
        let replacedActive = credentials.contains {
            $0.endpointURLString == credential.endpointURLString && $0.toDomain().connectionId == activeConnectionId
        }
        let kept = credentials.filter { $0.endpointURLString != credential.endpointURLString }
        let insertionIndex = credentials.firstIndex { $0.endpointURLString == credential.endpointURLString } ?? kept.count
        let merged = Array(kept.prefix(insertionIndex)) + [credential] + Array(kept.dropFirst(insertionIndex))
        return SavedConnections(
            credentials: merged,
            activeConnectionId: (activate || replacedActive) ? incomingId : activeConnectionId,
            lastEndpointURLString: activate ? credential.endpointURLString : lastEndpointURLString
        ).toDomain()
    }

    public func activating(connectionId: String) throws -> SavedConnectionsDomain {
        guard credential(connectionId: connectionId) != nil else {
            throw DomainError.notFound("找不到連線 \(connectionId)")
        }
        return SavedConnections(
            credentials: credentials,
            activeConnectionId: connectionId,
            lastEndpointURLString: lastEndpointURLString
        ).toDomain()
    }

    /// Removes a connection; when the active one is removed the first remaining connection becomes active.
    public func removing(connectionId: String) -> SavedConnectionsDomain {
        let remaining = credentials.filter { $0.toDomain().connectionId != connectionId }
        let nextActive = activeConnectionId == connectionId ? nil : activeConnectionId
        return SavedConnections(
            credentials: remaining,
            activeConnectionId: nextActive,
            lastEndpointURLString: lastEndpointURLString
        ).toDomain()
    }

    public func toEntity() -> SavedConnections {
        SavedConnections(
            credentials: credentials,
            activeConnectionId: activeConnectionId,
            lastEndpointURLString: lastEndpointURLString
        )
    }

    public func toDto() -> SavedConnectionsDto {
        SavedConnectionsDto(
            connections: credentials.map { $0.toDomain().toDto(isActive: $0.toDomain().connectionId == activeConnectionId) },
            activeConnectionId: activeConnectionId,
            lastEndpoint: lastEndpointURLString ?? ""
        )
    }
}
