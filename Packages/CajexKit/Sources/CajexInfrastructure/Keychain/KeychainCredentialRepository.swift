import Foundation
import Security
import CajexDomain

/// Persists device credentials exclusively in Apple Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
/// Plaintext storage in UserDefaults or app files is strictly prohibited by the Cajex Remote MVP specification (§4.2).
public final class KeychainCredentialRepository: ICredentialRepository, Sendable {
    private let service: String
    private let account: String

    public init(service: String = "dev.cajex.mobile.credentials", account: String = "paired-daemon-session") {
        self.service = service
        self.account = account
    }

    public func load() throws -> DeviceCredential? {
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
            return nil
        }
        guard status == errSecSuccess, let data = item as? Data else {
            throw DomainError.storageFailure("Keychain 讀取失敗 (OSStatus \(status))")
        }
        do {
            return try JSONDecoder().decode(DeviceCredential.self, from: data)
        } catch {
            try? clear()
            throw DomainError.storageFailure("Keychain 資料解析失敗，已清除異常憑證")
        }
    }

    public func save(_ credential: DeviceCredential) throws {
        let encoded: Data
        do {
            encoded = try JSONEncoder().encode(credential)
        } catch {
            throw DomainError.storageFailure("無法編碼憑證：\(error.localizedDescription)")
        }

        try clear()

        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: encoded,
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw DomainError.storageFailure("Keychain 寫入失敗 (OSStatus \(status))")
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
