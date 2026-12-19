import Foundation

final class MemoryCredentials: CredentialStorage {
    var values: [UUID: String] = [:]
    var failWrites = false
    var onSet: (() throws -> Void)?
    var onRemove: (() -> Void)?
    func password(for id: UUID) throws -> String? { values[id] }
    func set(_ password: String, for id: UUID) throws {
        if failWrites { throw Failure.injected }
        values[id] = password
        try onSet?()
    }
    func remove(for id: UUID) throws { values.removeValue(forKey: id); onRemove?() }
}
enum Failure: Error { case injected, expectedFailure }

final class MemoryKeychainItems: KeychainItemStorage, @unchecked Sendable {
    struct Key: Hashable { let service: String; let account: String }
    var items: [Key: Data] = [:]
    /// Services whose deletes fail.
    var failDeletes: Set<String> = []
    func read(service: String, account: String) throws -> Data? { items[Key(service: service, account: account)] }
    func add(_ data: Data, service: String, account: String) throws -> Bool {
        let key = Key(service: service, account: account)
        guard items[key] == nil else { return false }
        items[key] = data
        return true
    }
    func update(_ data: Data, service: String, account: String) throws -> Bool {
        let key = Key(service: service, account: account)
        guard items[key] != nil else { return false }
        items[key] = data
        return true
    }
    func delete(service: String, account: String) throws {
        if failDeletes.contains(service) { throw Failure.injected }
        items.removeValue(forKey: Key(service: service, account: account))
    }
}

@main struct StorageTests {
    @MainActor static func main() throws {
        try legacyMigration()
        try failedMigrationPreservesSource()
        try defaultsMigration()
        try bothLegacySourcesMigrate()
        try corruptStoreCannotBeOverwritten()
        try fileFailureRestoresCredentials()
        try failedMetadataMigrationPreservesSource()
        try rollbackFailureIsReported()
        try existingStoreImportsLegacyWithoutReplacingEdits()
        try cleanupFailureRetriesWithoutDuplicates()
        try portValidation()
        try previousStoreMoves()
        try previousAndOlderStoresMigrate()
        try unreadablePreviousStoreStaysInPlace()
        try failedPreviousStoreMoveRetries()
        try passwordSavedUnderPreviousServiceIsFound()
        try currentPasswordWinsOverPreviousService()
        try interruptedServiceMoveKeepsPassword()
        try removedPasswordDoesNotReturn()
        try failedRemovalKeepsCurrentPassword()
        try pinSavedUnderPreviousServiceIsNotReplaced()
        print("Storage tests passed (21 scenarios)")
    }

    static func directory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func connection(_ id: UUID = UUID()) -> SavedConnection {
        SavedConnection(id: id, name: "Mac", host: "mac.local", port: 5900, username: "me", lastConnected: nil)
    }
    static func legacyData(_ id: UUID) -> Data {
        Data("""
        [{"id":"\(id)","name":"Mac","host":"mac.local","port":5900,"username":"me","password":"secret"}]
        """.utf8)
    }
    static func previousData(_ id: UUID) throws -> Data {
        try JSONEncoder().encode([connection(id)])
    }
    static func previousFile(_ dir: URL) -> URL { dir.appendingPathComponent(ConnectionStore.previousFileName) }
    static func storeFile(_ dir: URL) -> URL { dir.appendingPathComponent(ConnectionStore.fileName) }

    static func expectFailure(_ operation: () throws -> Void) throws {
        do { try operation() } catch { return }
        throw Failure.expectedFailure
    }
    @MainActor static func legacyMigration() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("connections.json")
        let id = UUID()
        try legacyData(id).write(to: legacy)
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(store.connections.count == 1, "Legacy connection should migrate")
        let password = try store.password(for: store.connections[0])
        precondition(password == "secret")
        let json = try String(contentsOf: file, encoding: .utf8)
        precondition(!json.contains("secret") && !json.contains("password"))
        precondition(!FileManager.default.fileExists(atPath: legacy.path))
        let reopened = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(reopened.connections == store.connections)
        try store.delete(store.connections[0])
        precondition(store.connections.isEmpty && credentials.values[id] == nil)
    }
    @MainActor static func failedMigrationPreservesSource() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("connections.json")
        let original = legacyData(UUID())
        try original.write(to: legacy)
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        credentials.failWrites = true
        let failed = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(failed.loadError != nil)
        let retained = try Data(contentsOf: legacy)
        precondition(retained == original && !FileManager.default.fileExists(atPath: file.path))
        try expectFailure { try failed.save(connection(), newPassword: "replacement") }
        credentials.failWrites = false
        let retried = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(retried.connections.count == 1 && retried.loadError == nil)
    }
    @MainActor static func defaultsMigration() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = "YonderStorageTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("mac.local", forKey: "lastHost")
        defaults.set("5901", forKey: "lastPort")
        defaults.set("me", forKey: "lastUsername")
        defaults.set("old-password", forKey: "lastPassword")
        let credentials = MemoryCredentials()
        credentials.failWrites = true
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let failed = ConnectionStore(fileURL: file, keychain: credentials, defaults: defaults)
        precondition(failed.loadError != nil && defaults.string(forKey: "lastPassword") == "old-password")
        credentials.failWrites = false
        let store = ConnectionStore(fileURL: file, keychain: credentials, defaults: defaults)
        precondition(store.connections.count == 1 && store.connections[0].port == 5901)
        let password = try store.password(for: store.connections[0])
        precondition(password == "old-password" && defaults.object(forKey: "lastPassword") == nil)
    }
    @MainActor static func bothLegacySourcesMigrate() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try legacyData(UUID()).write(to: dir.appendingPathComponent("connections.json"))
        let suite = "YonderStorageTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("second.local", forKey: "lastHost")
        defaults.set("second-secret", forKey: "lastPassword")
        let store = ConnectionStore(fileURL: dir.appendingPathComponent("yonder-remote-connections.json"), keychain: MemoryCredentials(), defaults: defaults)
        precondition(store.connections.count == 2, "Both legacy sources must migrate")
        precondition(defaults.object(forKey: "lastPassword") == nil)
    }
    @MainActor static func corruptStoreCannotBeOverwritten() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let corrupt = Data("not JSON".utf8)
        try corrupt.write(to: file)
        let store = ConnectionStore(fileURL: file, keychain: MemoryCredentials())
        precondition(store.loadError != nil)
        try expectFailure { try store.save(connection(), newPassword: "password") }
        try expectFailure { try store.delete(connection()) }
        try expectFailure { try store.markConnected(connection()) }
        let after = try Data(contentsOf: file)
        precondition(after == corrupt)
    }
    @MainActor static func fileFailureRestoresCredentials() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        let saved = connection()
        try store.save(saved, newPassword: "original")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        try expectFailure { try store.save(saved, newPassword: "replacement") }
        let password = try store.password(for: saved)
        precondition(password == "original" && store.connections == [saved])
        try expectFailure { try store.delete(saved) }
        let restored = try store.password(for: saved)
        precondition(restored == "original" && store.connections == [saved])
    }
    @MainActor static func failedMetadataMigrationPreservesSource() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("connections.json")
        let original = legacyData(UUID())
        try original.write(to: legacy)
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        credentials.onSet = { try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false) }
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(store.loadError != nil)
        let retained = try Data(contentsOf: legacy)
        precondition(retained == original)
        try FileManager.default.removeItem(at: file)
        credentials.onSet = nil
        let retry = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(retry.connections.count == 1 && retry.loadError == nil)
    }
    @MainActor static func rollbackFailureIsReported() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        let saved = connection()
        try store.save(saved, newPassword: "original")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        credentials.onRemove = { credentials.failWrites = true }
        do {
            try store.delete(saved)
            throw Failure.expectedFailure
        } catch ConnectionStorageError.rollbackFailed(let write, let rollback) {
            precondition((write as NSError).domain == NSCocoaErrorDomain)
            precondition(rollback is Failure)
            precondition(store.connections == [saved])
        }
    }
    @MainActor static func existingStoreImportsLegacyWithoutReplacingEdits() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let saved = connection()
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        try store.save(saved, newPassword: "new-secret")
        try legacyData(saved.id).write(to: dir.appendingPathComponent("connections.json"))
        let reopened = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(reopened.connections == [saved])
        let password = try reopened.password(for: saved)
        precondition(password == "new-secret")
        precondition(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("connections.json").path))
    }
    @MainActor static func cleanupFailureRetriesWithoutDuplicates() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let legacy = dir.appendingPathComponent("connections.json")
        try legacyData(UUID()).write(to: legacy)
        let suite = "YonderStorageTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("second.local", forKey: "lastHost")
        defaults.set("defaults-secret", forKey: "lastPassword")
        let file = dir.appendingPathComponent("yonder-remote-connections.json")
        let credentials = MemoryCredentials()
        let failed = ConnectionStore(fileURL: file, keychain: credentials, defaults: defaults,
            removeLegacyFile: { _ in throw Failure.injected })
        precondition(failed.connections.count == 2 && failed.loadError != nil)
        precondition(FileManager.default.fileExists(atPath: legacy.path))
        precondition(defaults.string(forKey: "lastPassword") == "defaults-secret")
        let retry = ConnectionStore(fileURL: file, keychain: credentials, defaults: defaults)
        precondition(retry.connections == failed.connections && retry.loadError == nil)
        precondition(!FileManager.default.fileExists(atPath: legacy.path))
        precondition(defaults.object(forKey: "lastPassword") == nil)
    }
    @MainActor static func previousStoreMoves() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let previous = previousFile(dir)
        let file = storeFile(dir)
        let id = UUID()
        try previousData(id).write(to: previous)
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(store.connections == [connection(id)] && store.loadError == nil)
        precondition(!FileManager.default.fileExists(atPath: previous.path))
        precondition(FileManager.default.fileExists(atPath: file.path))
        try store.save(connection(), newPassword: "password")
        let reopened = ConnectionStore(fileURL: file, keychain: credentials)
        let added = try reopened.password(for: reopened.connections.first { $0.id != id }!)
        precondition(reopened.connections.count == 2 && added == "password")
    }
    @MainActor static func previousAndOlderStoresMigrate() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let previous = previousFile(dir)
        let file = storeFile(dir)
        let saved = connection()
        let legacyID = UUID()
        try previousData(saved.id).write(to: previous)
        try legacyData(legacyID).write(to: dir.appendingPathComponent("connections.json"))
        let credentials = MemoryCredentials()
        let store = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(store.connections.count == 2 && store.loadError == nil)
        precondition(store.connections.contains { $0.id == saved.id } && store.connections.contains { $0.id == legacyID })
        precondition(credentials.values.count == 1 && credentials.values[legacyID] == "secret")
        precondition(!FileManager.default.fileExists(atPath: previous.path))
        precondition(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("connections.json").path))
        let again = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(again.connections == store.connections)
    }
    @MainActor static func unreadablePreviousStoreStaysInPlace() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let previous = previousFile(dir)
        let file = storeFile(dir)
        let original = Data("not JSON".utf8)
        try original.write(to: previous)
        let store = ConnectionStore(fileURL: file, keychain: MemoryCredentials())
        precondition(store.loadError != nil && store.connections.isEmpty)
        try expectFailure { try store.save(connection(), newPassword: "password") }
        let retained = try Data(contentsOf: previous)
        precondition(retained == original && !FileManager.default.fileExists(atPath: file.path))
    }
    @MainActor static func failedPreviousStoreMoveRetries() throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let previous = previousFile(dir)
        let file = storeFile(dir)
        let id = UUID()
        let original = try previousData(id)
        try original.write(to: previous)
        let credentials = MemoryCredentials()
        let failed = ConnectionStore(fileURL: file, keychain: credentials, movePreviousStore: { _, _ in throw Failure.injected })
        precondition(failed.loadError != nil && failed.connections.isEmpty)
        try expectFailure { try failed.save(connection(), newPassword: "password") }
        let retained = try Data(contentsOf: previous)
        precondition(retained == original && !FileManager.default.fileExists(atPath: file.path))
        let retried = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(retried.connections == [connection(id)] && retried.loadError == nil)
        let again = ConnectionStore(fileURL: file, keychain: credentials)
        precondition(again.connections == retried.connections && !FileManager.default.fileExists(atPath: previous.path))
    }

    static let currentCredentials = RenamedKeychainService.credentials.current
    static var previousCredentials: String {
        // Passwords on installed devices still sit under the earlier name.
        guard let name = RenamedKeychainService.credentials.previous.first, name != currentCredentials else {
            preconditionFailure("The earlier credentials service name must stay listed")
        }
        return name
    }

    /// A password saved by a build that used the earlier service name must
    /// still reach the session; without it High Performance sign-in fails.
    static func passwordSavedUnderPreviousServiceIsFound() throws {
        let storage = MemoryKeychainItems()
        let id = UUID()
        storage.items[.init(service: previousCredentials, account: id.uuidString)] = Data("secret".utf8)
        let keychain = CredentialKeychain(storage: storage)
        do { let value = try keychain.password(for: id); precondition(value == "secret", "Password under the earlier service name was lost") }
        precondition(storage.items[.init(service: currentCredentials, account: id.uuidString)] == Data("secret".utf8))
        precondition(storage.items[.init(service: previousCredentials, account: id.uuidString)] == nil)
        do { let value = try keychain.password(for: id); precondition(value == "secret") }
    }
    static func currentPasswordWinsOverPreviousService() throws {
        let storage = MemoryKeychainItems()
        let id = UUID()
        storage.items[.init(service: previousCredentials, account: id.uuidString)] = Data("old".utf8)
        let keychain = CredentialKeychain(storage: storage)
        try keychain.set("new", for: id)
        do { let value = try keychain.password(for: id); precondition(value == "new") }
    }
    /// The old copy can't be deleted: the password still reads, and a later
    /// read clears the old copy so only the current item remains.
    static func interruptedServiceMoveKeepsPassword() throws {
        let storage = MemoryKeychainItems()
        let id = UUID()
        let current = MemoryKeychainItems.Key(service: currentCredentials, account: id.uuidString)
        storage.items[.init(service: previousCredentials, account: id.uuidString)] = Data("secret".utf8)
        storage.failDeletes = [previousCredentials]
        let keychain = CredentialKeychain(storage: storage)
        do { let value = try keychain.password(for: id); precondition(value == "secret") }
        precondition(storage.items.count == 2 && storage.items[current] == Data("secret".utf8))
        try keychain.set("changed", for: id)
        storage.failDeletes = []
        do { let value = try keychain.password(for: id); precondition(value == "changed") }
        precondition(storage.items == [current: Data("changed".utf8)], "Old copy should be gone after retry")
    }
    static func removedPasswordDoesNotReturn() throws {
        let storage = MemoryKeychainItems()
        let id = UUID()
        storage.items[.init(service: currentCredentials, account: id.uuidString)] = Data("new".utf8)
        storage.items[.init(service: previousCredentials, account: id.uuidString)] = Data("old".utf8)
        let keychain = CredentialKeychain(storage: storage)
        try keychain.remove(for: id)
        do { let value = try keychain.password(for: id); precondition(value == nil && storage.items.isEmpty) }
    }
    /// If the old copy can't be deleted, removal fails and the current password
    /// stays, so the outdated copy never takes its place.
    static func failedRemovalKeepsCurrentPassword() throws {
        let storage = MemoryKeychainItems()
        let id = UUID()
        let current = MemoryKeychainItems.Key(service: currentCredentials, account: id.uuidString)
        storage.items[current] = Data("new".utf8)
        storage.items[.init(service: previousCredentials, account: id.uuidString)] = Data("old".utf8)
        storage.failDeletes = [previousCredentials]
        let keychain = CredentialKeychain(storage: storage)
        try expectFailure { try keychain.remove(for: id) }
        do { let value = try keychain.password(for: id); precondition(value == "new", "Outdated password came back") }
        storage.failDeletes = []
        try keychain.remove(for: id)
        do { let value = try keychain.password(for: id); precondition(value == nil && storage.items.isEmpty) }
    }
    /// Pins are insert-only: one saved under the earlier name must block a new one.
    static func pinSavedUnderPreviousServiceIsNotReplaced() throws {
        let storage = MemoryKeychainItems()
        let pins = RenamedKeychainService(RenamedKeychainService.serverPins, storage: storage)
        guard let previous = RenamedKeychainService.serverPins.previous.first,
              previous != RenamedKeychainService.serverPins.current else {
            preconditionFailure("The earlier server-pin service name must stay listed")
        }
        storage.items[.init(service: previous, account: "mac")] = Data([1])
        do { let value = try pins.add(Data([2]), account: "mac"); precondition(value == false) }
        let saved = try pins.read(account: "mac")
        precondition(saved == Data([1]))
    }

    @MainActor static func portValidation() throws {
        for value in ["", "0", "65536", "-1", "oops", "5900.5"] {
            try expectFailure { _ = try ConnectionStore.parsePort(value) }
        }
        let low = try ConnectionStore.parsePort("1")
        let high = try ConnectionStore.parsePort("65535")
        precondition(low == 1 && high == 65535)
    }
}
