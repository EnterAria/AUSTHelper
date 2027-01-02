import Foundation
import Observation
import Security

private enum Vault {
    private static func query(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Bundle.main.bundleIdentifier ?? "AUSTHelper",
            kSecAttrAccount as String: key
        ]
    }

    static func load<T: Decodable>(_ type: T.Type, _ key: String) throws -> T? {
        var request = query(key)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw ServiceError.storage }
        return try JSONDecoder().decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, _ key: String) throws {
        let request = query(key)
        let attributes: [String: Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: try JSONEncoder().encode(value)
        ]
        var status = SecItemUpdate(request as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(request.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ServiceError.storage }
    }

    static func remove(_ key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ServiceError.storage }
    }
}

@MainActor @Observable
final class Account {
    private static let bundledKey = (Bundle.main.object(forInfoDictionaryKey: "AUSTMobileJwKey") as? String)?.trimmed.nonempty
    let service: Service
    private(set) var session: Session?
    private(set) var expired = false
    private(set) var hasKey = false
    private(set) var storageError: String?
    private var revision = UUID()
    private var renewal: Task<Session, Error>?

    var signedIn: Bool { session != nil && !expired }
    var allowsKeyEntry: Bool { service == .academic && Self.bundledKey == nil }
    var automatic: Bool { session?.savedPassword != nil }
    var owner: UUID? { session?.owner }

    init(_ service: Service) {
        self.service = service
        do {
            session = try Vault.load(Session.self, service.rawValue)
            if allowsKeyEntry { hasKey = try Vault.load(String.self, "mobile-key")?.trimmed.nonempty != nil }
        } catch {
            storageError = ServiceError.storage.localizedDescription
        }
    }

    private func loginKey(_ input: String = "") throws -> String {
        guard service == .academic else { return "" }
        if let key = Self.bundledKey ?? input.trimmed.nonempty { return key }
        return try Vault.load(String.self, "mobile-key")?.trimmed ?? ""
    }

    func login(_ account: String, password: String, remember: Bool, inputKey: String) async throws {
        resetRequests()
        let request = revision
        let key = try loginKey(inputKey)
        var next = try await service.login(account: account, password: password, key: key)
        try check(request)
        if let session, session.account == account { next.owner = session.owner }
        next.savedPassword = remember ? password : nil
        if allowsKeyEntry && !inputKey.trimmed.isEmpty {
            try Vault.save(key, "mobile-key")
            hasKey = true
        }
        try save(next)
    }

    func forgetKey() throws {
        try Vault.remove("mobile-key")
        hasKey = false
    }

    func disableAutoLogin() throws {
        guard var next = session else { return }
        next.savedPassword = nil
        try Vault.save(next, service.rawValue)
        resetRequests()
        session = next
    }

    func logout() throws {
        try Vault.remove(service.rawValue)
        resetRequests()
        session = nil
        expired = false
        storageError = nil
    }

    private func save(_ next: Session) throws {
        try Vault.save(next, service.rawValue)
        session = next
        expired = false
        storageError = nil
    }

    private func resetRequests() {
        revision = UUID()
        renewal?.cancel()
        renewal = nil
    }

    private func check(_ request: UUID) throws {
        try Task.checkCancellation()
        guard revision == request else { throw CancellationError() }
    }

    private func renew(_ old: Session, request: UUID) async throws -> Session {
        try check(request)
        if let current = session, current.token != old.token { return current }
        if let renewal { return try await renewal.value }
        guard let password = old.savedPassword, !expired else {
            expired = true
            throw ServiceError.expired
        }
        let task = Task { () throws -> Session in
            defer { if revision == request { renewal = nil } }
            do {
                let key = try loginKey()
                var next = try await service.login(account: old.account, password: password, key: key)
                try check(request)
                next.owner = old.owner
                next.savedPassword = password
                try save(next)
                return next
            } catch let error as ServiceError {
                if revision == request { expired = true }
                throw error
            }
        }
        renewal = task
        return try await task.value
    }

    func perform<T>(_ operation: (Session) async throws -> T) async throws -> T {
        guard let session, !expired else { throw ServiceError.expired }
        let request = revision
        let result: T
        do {
            result = try await operation(session)
        } catch let error as ServiceError {
            try check(request)
            // Retry only when the service confirms expiry, never on a transport failure.
            switch error {
            case .expired: break
            case .rejected where service == .academic:
                guard (try? await MobileAPI(session: session).valid()) == false else { throw error }
            default: throw error
            }
            let current = try await renew(session, request: request)
            try check(request)
            result = try await operation(current)
        }
        try check(request)
        return result
    }
}
