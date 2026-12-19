import Foundation

/// Independent of VNCColorQuality: selecting HP never overwrites the user's
/// lossless/low-latency preference for the standard connection path.
enum DeskPadConnectionMode: String, CaseIterable, Identifiable, Sendable {
    case standard
    case highPerformanceExperimental

    static let storageKey = "deskpadConnectionMode"
    static let defaultMode = Self.standard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: "Standard Screen Sharing"
        case .highPerformanceExperimental: "High Performance with Sound (Experimental)"
        }
    }
    var usesHighPerformance: Bool { self == .highPerformanceExperimental }
    var detail: String {
        switch self {
        case .standard: "Uses Lossless or Low Latency display mode. Sound isn't shared."
        case .highPerformanceExperimental:
            "Shows the Mac's screen as it is and streams its sound. It doesn't change the Mac's resolution or hide its screen. You confirm you trust the server on the first connection. An unsupported video layout ends the connection."
        }
    }
    /// Unknown stored values fail back to the ordinary VNC path, never HP.
    static func restored(from rawValue: String?) -> Self {
        rawValue.flatMap(Self.init(rawValue:)) ?? .standard
    }
}
