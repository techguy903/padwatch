import Foundation
import Security

public enum TokenStoreError: Error, Equatable {
    case status(OSStatus)
    case invalidData
}

public protocol TokenStoring: Sendable {
    func loadBearerToken() throws -> String?
    func saveBearerToken(_ token: String) throws
    func deleteBearerToken() throws
}

public final class InMemoryTokenStore: TokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    public init() {}

    public func loadBearerToken() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    public func saveBearerToken(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        defer { lock.unlock() }
        self.token = trimmed.isEmpty ? nil : trimmed
    }

    public func deleteBearerToken() throws {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }
}

public struct KeychainTokenStore: TokenStoring {
    public var service: String
    public var account: String

    public init(service: String = "com.liftofftv.tvos", account: String = "x-api-bearer") {
        self.service = service
        self.account = account
    }

    public func loadBearerToken() throws -> String? {
        let query = baseQuery(returningData: true)
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw TokenStoreError.status(status) }
        guard let data = item as? Data, let string = String(data: data, encoding: .utf8) else {
            throw TokenStoreError.invalidData
        }
        return string
    }

    public func saveBearerToken(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try deleteBearerToken()
            return
        }
        let data = Data(trimmed.utf8)
        let query = baseQuery(returningData: false)
        var attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        #if !os(macOS)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        #endif
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var add = query
            for (key, value) in attributes {
                add[key] = value
            }
            let status = SecItemAdd(add as CFDictionary, nil)
            guard status == errSecSuccess else { throw TokenStoreError.status(status) }
            return
        }
        guard update == errSecSuccess else { throw TokenStoreError.status(update) }
    }

    public func deleteBearerToken() throws {
        let status = SecItemDelete(baseQuery(returningData: false) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw TokenStoreError.status(status)
        }
    }

    private func baseQuery(returningData: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if returningData {
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
        }
        return query
    }
}
