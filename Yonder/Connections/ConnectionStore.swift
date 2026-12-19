import Foundation
import Observation
import Security

struct SavedConnection: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var host: String
    var port: UInt16
    var username: String
    var lastConnected: Date?

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? host : trimmed
    }
}

enum ConnectionValidationError: LocalizedError {
    case emptyHost
    case invalidHost
    case invalidPort

    var errorDescription: String? {
        switch self {
        case .emptyHost:
            "Enter a host."
        case .invalidHost:
            "The host can't contain spaces or a path."
        case .invalidPort:
            "The port must be a number from 1 to 65535."
        }
    }
}

protocol CredentialStorage {
    func password(for id: UUID) throws -> String?
    func set(_ password: String, for id: UUID) throws
    func remove(for id: UUID) throws
}

enum ConnectionStorageError: LocalizedError {
    case unreadableStore
    case rollbackFailed(Error, Error)
    var errorDescription: String? {
        switch self {
        case .unreadableStore: "Couldn't read saved connections, so they can't be changed. Restore the original file, then reopen Yonder."
        case let .rollbackFailed(write, rollback): "Save failed: \(write.localizedDescription). Restoring credentials also failed: \(rollback.localizedDescription)"
        }
    }
}

@Observable
@MainActor
final class ConnectionStore {
    private(set) var connections: [SavedConnection] = []
    private(set) var loadError: String?

    private let fileURL: URL
    private let keychain: any CredentialStorage
    private var writable = true
    private let removeLegacyFile: (URL) throws -> Void
    private let movePreviousStore: (URL, URL) throws -> Void

    nonisolated static let fileName = "yonder-remote-connections.json"
    /// Builds before this one saved under this name. It is renamed on first launch.
    nonisolated static let previousFileName = "deskpad-connections.json"

    init(fileURL: URL? = nil, keychain: (any CredentialStorage)? = nil, defaults: UserDefaults = .standard,
         removeLegacyFile: @escaping (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) },
         movePreviousStore: @escaping (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }) {
        self.fileURL = fileURL ?? FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask
        )[0].appendingPathComponent(Self.fileName)
        self.keychain = keychain ?? CredentialKeychain()
        self.removeLegacyFile = removeLegacyFile
        self.movePreviousStore = movePreviousStore
        do {
            try adoptPreviousStore()
            if FileManager.default.fileExists(atPath: self.fileURL.path) {
                connections = try Self.readConnections(from: self.fileURL)
            }
            try migrateLegacy(defaults: defaults)
        } catch {
            writable = false
            loadError = "Couldn't read saved connections: \(error.localizedDescription)"
        }
    }

    /// Carries over the connections an earlier build saved. The old file is read
    /// before it is renamed, so an unreadable one stays in place until it is restored.
    private func adoptPreviousStore() throws {
        let previousURL = fileURL.deletingLastPathComponent().appendingPathComponent(Self.previousFileName)
        guard !FileManager.default.fileExists(atPath: fileURL.path),
              FileManager.default.fileExists(atPath: previousURL.path) else { return }
        let saved = try Self.readConnections(from: previousURL)
        try movePreviousStore(previousURL, fileURL)
        connections = saved
    }

    private func migrateLegacy(defaults: UserDefaults) throws {
        let legacyURL = fileURL.deletingLastPathComponent().appendingPathComponent("connections.json")
        var passwords: [UUID: String] = [:]
        let legacyExists = FileManager.default.fileExists(atPath: legacyURL.path)
        var migrated: [SavedConnection] = []
        if legacyExists {
            let data = try Data(contentsOf: legacyURL)
            migrated = try JSONDecoder().decode([SavedConnection].self, from: data)
            let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
            for row in rows {
                if let rawID = row["id"] as? String, let id = UUID(uuidString: rawID), let password = row["password"] as? String {
                    passwords[id] = password
                }
            }
        }
        let hasDefaults = defaults.string(forKey: "lastHost")?.isEmpty == false
        if let host = defaults.string(forKey: "lastHost"), !host.isEmpty {
            let port = try Self.parsePort(defaults.string(forKey: "lastPort") ?? "5900")
            try Self.validate(host: host, port: port)
            // Persist only an identifier so interrupted retries reuse the same Keychain account.
            let tokenKey = "deskpadLegacyConnectionID"
            let id = defaults.string(forKey: tokenKey).flatMap(UUID.init(uuidString:)) ?? UUID()
            defaults.set(id.uuidString, forKey: tokenKey)
            let connection = SavedConnection(id: id, name: "", host: host, port: port,
                username: defaults.string(forKey: "lastUsername") ?? "", lastConnected: nil)
            migrated.append(connection)
            passwords[connection.id] = defaults.string(forKey: "lastPassword") ?? ""
        }
        guard legacyExists || hasDefaults else { return }
        // Keep every legacy source intact until credentials and merged metadata are durable.
        // Existing records and credentials take precedence over stale legacy snapshots.
        var merged = connections
        for connection in migrated {
            try Self.validate(host: connection.host, port: connection.port)
            if let password = passwords[connection.id], try keychain.password(for: connection.id) == nil {
                try keychain.set(password, for: connection.id)
            }
            if !merged.contains(where: { $0.id == connection.id }) { merged.append(connection) }
        }
        try Self.writeConnections(merged, to: fileURL)
        connections = merged
        // A cleanup error remains visible, and the next launch repeats this idempotent merge.
        if legacyExists { try removeLegacyFile(legacyURL) }
        if hasDefaults {
            // Remove the secret first; an interrupted cleanup must not orphan a password without its host.
            for key in ["lastPassword", "lastUsername", "lastPort", "lastHost", "deskpadLegacyConnectionID"] {
                defaults.removeObject(forKey: key)
            }
        }
    }

    private func requireWritable() throws {
        guard writable else { throw ConnectionStorageError.unreadableStore }
    }

    private func restore(_ password: String?, for id: UUID, after error: Error) throws -> Never {
        do {
            if let password { try keychain.set(password, for: id) }
            else { try keychain.remove(for: id) }
        } catch let rollback {
            throw ConnectionStorageError.rollbackFailed(error, rollback)
        }
        throw error
    }

    func save(_ connection: SavedConnection, newPassword: String?) throws {
        try requireWritable()
        try Self.validate(host: connection.host, port: connection.port)
        let previousPassword = try keychain.password(for: connection.id)
        let password = newPassword?.isEmpty == false ? newPassword : nil

        if let password {
            try keychain.set(password, for: connection.id)
        }

        var updated = connections
        if let index = updated.firstIndex(where: { $0.id == connection.id }) {
            updated[index] = connection
        } else {
            updated.append(connection)
        }

        do {
            try Self.writeConnections(updated, to: fileURL)
            connections = updated.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            loadError = nil
        } catch {
            if password != nil {
                try restore(previousPassword, for: connection.id, after: error)
            }
            throw error
        }
    }

    func delete(_ connection: SavedConnection) throws {
        try requireWritable()
        let previousPassword = try keychain.password(for: connection.id)
        try keychain.remove(for: connection.id)

        let updated = connections.filter { $0.id != connection.id }
        do {
            try Self.writeConnections(updated, to: fileURL)
            connections = updated
            loadError = nil
        } catch {
            try restore(previousPassword, for: connection.id, after: error)
        }
    }

    func markConnected(_ connection: SavedConnection) throws {
        try requireWritable()
        var updated = connections
        guard let index = updated.firstIndex(where: { $0.id == connection.id }) else { return }
        updated[index].lastConnected = .now
        try Self.writeConnections(updated, to: fileURL)
        connections = updated
    }

    func hasPassword(for connection: SavedConnection) throws -> Bool {
        try keychain.password(for: connection.id) != nil
    }

    func password(for connection: SavedConnection) throws -> String? {
        try keychain.password(for: connection.id)
    }

    static func validate(host: String, port: UInt16) throws {
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { throw ConnectionValidationError.emptyHost }
        guard !host.contains(where: \.isWhitespace), !host.contains("/") else {
            throw ConnectionValidationError.invalidHost
        }
        guard port > 0 else { throw ConnectionValidationError.invalidPort }
    }

    static func parsePort(_ value: String) throws -> UInt16 {
        guard let port = UInt16(value), port > 0 else {
            throw ConnectionValidationError.invalidPort
        }
        return port
    }

    private static func readConnections(from url: URL) throws -> [SavedConnection] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([SavedConnection].self, from: data)
    }

    private static func writeConnections(_ connections: [SavedConnection], to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(connections)
        try data.write(to: url, options: .atomic)
    }
}


struct CredentialKeychain: CredentialStorage {
    private let items: RenamedKeychainService

    init(storage: any KeychainItemStorage = SystemKeychainItems()) {
        items = RenamedKeychainService(RenamedKeychainService.credentials, storage: storage)
    }

    func password(for id: UUID) throws -> String? {
        guard let data = try items.read(account: id.uuidString) else { return nil }
        guard let password = String(data: data, encoding: .utf8) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecDecode),
                          userInfo: [NSLocalizedDescriptionKey: "Keychain error (\(errSecDecode))"])
        }
        return password
    }

    func set(_ password: String, for id: UUID) throws {
        try items.set(Data(password.utf8), account: id.uuidString)
    }

    func remove(for id: UUID) throws {
        try items.remove(account: id.uuidString)
    }
}

/// Generic-password Keychain operations for one service and account.
protocol KeychainItemStorage: Sendable {
    func read(service: String, account: String) throws -> Data?
    /// Returns false when the item already exists.
    func add(_ data: Data, service: String, account: String) throws -> Bool
    /// Returns false when there is no item to update.
    func update(_ data: Data, service: String, account: String) throws -> Bool
    func delete(service: String, account: String) throws
}

struct SystemKeychainItems: KeychainItemStorage {
    func read(service: String, account: String) throws -> Data? {
        var query = Self.query(service: service, account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Self.error(status) }
        return data
    }

    func add(_ data: Data, service: String, account: String) throws -> Bool {
        var query = Self.query(service: service, account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        guard status == errSecSuccess else { throw Self.error(status) }
        return true
    }

    func update(_ data: Data, service: String, account: String) throws -> Bool {
        let attributes = [kSecValueData as String: data]
        let status = SecItemUpdate(Self.query(service: service, account: account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound { return false }
        guard status == errSecSuccess else { throw Self.error(status) }
        return true
    }

    func delete(service: String, account: String) throws {
        let status = SecItemDelete(Self.query(service: service, account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Self.error(status) }
    }

    private static func query(service: String, account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func error(_ status: OSStatus) -> NSError {
        NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: "Keychain error (\(status))"])
    }
}

/// Keychain items for a service that builds before this one saved under other
/// names. An item found only under an earlier name moves to the current name the
/// first time it is read, so renaming the service never loses saved data.
struct RenamedKeychainService: Sendable {
    /// Saved passwords. Builds before 2026-12-19 used the first earlier name.
    static let credentials = (current: "com.shayonpal.yonder.credentials",
                              previous: ["com.africastart.DeskPad.credentials"])
    /// High Performance server key pins. Builds before 2026-12-19 used the first earlier name.
    static let serverPins = (current: "com.shayonpal.yonder.hp-server-pins",
                             previous: ["com.africastart.DeskPad.hp-server-pins"])

    let current: String
    let previous: [String]
    let storage: any KeychainItemStorage

    init(_ names: (current: String, previous: [String]), storage: any KeychainItemStorage = SystemKeychainItems()) {
        current = names.current
        previous = names.previous
        self.storage = storage
    }

    func read(account: String) throws -> Data? {
        var data = try storage.read(service: current, account: account)
        for name in previous {
            guard let old = try storage.read(service: name, account: account) else { continue }
            if data == nil {
                // Copy before deleting, so an interrupted move leaves a copy rather than none.
                // A competing writer's item wins over the old copy.
                data = try storage.add(old, service: current, account: account)
                    ? old : try storage.read(service: current, account: account)
            }
            // The current item wins. A failed delete leaves a duplicate that the
            // next read deletes again; it never replaces the current item.
            try? storage.delete(service: name, account: account)
        }
        return data
    }

    /// Returns false when the item already exists under any name.
    func add(_ data: Data, account: String) throws -> Bool {
        guard try read(account: account) == nil else { return false }
        return try storage.add(data, service: current, account: account)
    }

    func set(_ data: Data, account: String) throws {
        if try storage.update(data, service: current, account: account) { return }
        if try storage.add(data, service: current, account: account) { return }
        // Another writer added the item between the two calls.
        guard try storage.update(data, service: current, account: account) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecItemNotFound),
                          userInfo: [NSLocalizedDescriptionKey: "Keychain error (\(errSecItemNotFound))"])
        }
    }

    /// Removes the item under every name. Old copies go first: if one can't be
    /// deleted, the current item stays, so an outdated copy can't come back.
    func remove(account: String) throws {
        for name in previous { try storage.delete(service: name, account: account) }
        try storage.delete(service: current, account: account)
    }
}
