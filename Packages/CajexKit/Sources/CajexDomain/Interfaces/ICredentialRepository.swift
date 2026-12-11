import Foundation

/// Secure persistence protocol for the saved host connections and their device credentials.
/// Implemented via iOS Keychain; sensitive data must never reach UserDefaults, plain files or logs.
public protocol ICredentialRepository: Sendable {
    /// Returns the saved connections collection (empty when nothing has been stored yet).
    func load() throws -> SavedConnections
    func save(_ connections: SavedConnections) throws
    func clear() throws
}
