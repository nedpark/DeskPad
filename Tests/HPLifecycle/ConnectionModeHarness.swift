import Foundation
@main struct ConnectionModeHarness {
    static func main() {
        precondition(YonderConnectionMode.restored(from: nil) == .standard)
        precondition(YonderConnectionMode.restored(from: "future-mode") == .standard)
        precondition(!YonderConnectionMode.defaultMode.usesHighPerformance)
        let suite = "DeskPad.ConnectionModeTests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("fullColor", forKey: "deskpadColorQuality")
        defaults.set(YonderConnectionMode.highPerformanceExperimental.rawValue,
                     forKey: YonderConnectionMode.storageKey)
        let fresh = UserDefaults(suiteName: suite)!
        precondition(YonderConnectionMode.restored(from: fresh.string(forKey: YonderConnectionMode.storageKey)).usesHighPerformance)
        defaults.set(YonderConnectionMode.standard.rawValue, forKey: YonderConnectionMode.storageKey)
        precondition(defaults.string(forKey: "deskpadColorQuality") == "fullColor")
        print("Connection mode defaults, explicit persisted opt-in and color preference isolation passed")
    }
}
