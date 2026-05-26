import Foundation
import Security

public protocol TailnetCredentialStore {
    func saveSecret(_ secret: String, account: String) throws
    func loadSecret(account: String) throws -> String?
    func deleteSecret(account: String) throws
}

public final class TailnetKeychainCredentialStore: TailnetCredentialStore {
    private let service: String

    public init(service: String = "TailnetKit") {
        self.service = service
    }

    public func saveSecret(_ secret: String, account: String) throws {
        try deleteSecret(account: account)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(secret.utf8)
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw TailnetError.credentialStore("Unable to save secret: \(status)")
        }
    }

    public func loadSecret(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw TailnetError.credentialStore("Unable to load secret: \(status)")
        }
        return String(data: data, encoding: .utf8)
    }

    public func deleteSecret(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TailnetError.credentialStore("Unable to delete secret: \(status)")
        }
    }
}

public struct TailnetAuthStorage {
    public let dataDirectory: URL
    public let authKeyAccount: String
    public let credentialStore: TailnetCredentialStore
    private let fileManager: FileManager

    public init(
        dataDirectory: URL,
        authKeyAccount: String = "auth-key",
        credentialStore: TailnetCredentialStore = TailnetKeychainCredentialStore(),
        fileManager: FileManager = .default
    ) {
        self.dataDirectory = dataDirectory
        self.authKeyAccount = authKeyAccount
        self.credentialStore = credentialStore
        self.fileManager = fileManager
    }

    public func saveAuthKey(_ authKey: String) throws {
        guard !authKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TailnetError.invalidConfiguration("authKey must not be empty")
        }
        try credentialStore.saveSecret(authKey, account: authKeyAccount)
    }

    public func storedAuthentication(fallback: TailnetConfiguration.Authentication = .interactive) throws -> TailnetConfiguration.Authentication {
        if let authKey = try credentialStore.loadSecret(account: authKeyAccount),
           !authKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .authKey(authKey)
        }
        return fallback
    }

    public func clearStoredAuth() throws {
        try credentialStore.deleteSecret(account: authKeyAccount)
    }

    public func clearNodeState() throws {
        if fileManager.fileExists(atPath: dataDirectory.path) {
            try fileManager.removeItem(at: dataDirectory)
        }
    }

    public func clear() throws {
        try clearNodeState()
        try credentialStore.deleteSecret(account: authKeyAccount)
    }
}
