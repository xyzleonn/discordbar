import Foundation
import Security

enum KeychainError: Error, LocalizedError {
    case status(OSStatus)
    var errorDescription: String? {
        switch self {
        case .status(let s): "Keychain error \(s) (\(SecCopyErrorMessageString(s, nil) as String? ?? "unknown"))"
        }
    }
}

/// Secrets (client secret, tokens) live only here. Never log values.
struct KeychainStore: Sendable {
    var service = "com.leon.DiscordBar"

    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func set(_ data: Data, account: String) throws {
        var q = query(account)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            q[kSecValueData as String] = data
            let add = SecItemAdd(q as CFDictionary, nil)
            guard add == errSecSuccess else { throw KeychainError.status(add) }
        } else if status != errSecSuccess {
            throw KeychainError.status(status)
        }
    }

    func get(account: String) throws -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        return out as? Data
    }

    func delete(account: String) throws {
        let status = SecItemDelete(query(account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.status(status) }
    }

    func setString(_ s: String, account: String) throws { try set(Data(s.utf8), account: account) }
    func getString(account: String) throws -> String? {
        try get(account: account).flatMap { String(data: $0, encoding: .utf8) }
    }
}
