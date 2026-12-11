import Foundation
import Security
import CajexDomain

/// Persists every saved host connection (one `SavedConnections` collection) in a single Apple Keychain item
/// using `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`.
/// Plaintext storage in UserDefaults or app files is strictly prohibited by the Cajex Remote MVP specification (§4.2).
public final class CredentialRepository: ICredentialRepository, Sendable {
    private let service: String
    private let account: String

    public init(service: String = "dev.cajex.mobile.credentials", account: String = "saved-connections") {
        self.service = service
        self.account = account
    }

    public func load() throws -> SavedConnections {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            return SavedConnections()
        }
        guard status == errSecSuccess, let data = item as? Data else {
            throw DomainError.storageFailure("Keychain 讀取失敗 (OSStatus \(status))")
        }
        do {
            return try JSONDecoder().decode(SavedConnections.self, from: data)
        } catch {
            throw DomainError.storageFailure("Keychain 資料解析失敗，請重新配對")
        }
    }

    public func save(_ connections: SavedConnections) throws {
        let encoded: Data
        do {
            encoded = try JSONEncoder().encode(connections)
        } catch {
            throw DomainError.storageFailure("無法編碼憑證：\(error.localizedDescription)")
        }

        let identity: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let updateStatus = SecItemUpdate(
            identity as CFDictionary,
            [
                kSecValueData as String: encoded,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ] as CFDictionary
        )
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw DomainError.storageFailure("Keychain 更新失敗 (OSStatus \(updateStatus))")
        }

        let attributes = identity.merging([
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: encoded,
        ]) { current, _ in current }
        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw DomainError.storageFailure("Keychain 寫入失敗 (OSStatus \(addStatus))")
        }
    }

    public func clear() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw DomainError.storageFailure("Keychain 清除失敗 (OSStatus \(status))")
        }
    }
}
