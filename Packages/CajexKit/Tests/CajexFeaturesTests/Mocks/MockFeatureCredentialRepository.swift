import Foundation
import CajexDomain

struct MockFeatureCredentialRepository: ICredentialRepository, Sendable {
    let stored: SavedConnections

    func load() throws -> SavedConnections { stored }
    func save(_ connections: SavedConnections) throws {}
    func clear() throws {}
}
