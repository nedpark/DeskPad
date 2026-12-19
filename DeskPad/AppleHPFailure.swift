import Foundation

nonisolated enum AppleHPFailure: Error, LocalizedError, Sendable {
    case unsupportedVideoLayout
    case playbackFailure
    case mediaIdleTimeout
    case videoStalled

    var errorDescription: String? {
        switch self {
        case .unsupportedVideoLayout:
            return "The Mac sent a High Performance screen layout DeskPad doesn't support. Reconnect using Standard Screen Sharing."
        case .playbackFailure:
            return "Couldn't play the High Performance screen or sound. Reconnect, or use Standard Screen Sharing."
        case .videoStalled:
            return "High Performance video stopped updating. Restoring the connection."
        case .mediaIdleTimeout:
            return "High Performance media from the Mac timed out. Check your network, then reconnect."
        }
    }
}

/// Callback-safe first terminal cause, recorded before canceling the connection.
nonisolated final class AppleHPTerminalFailure: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: AppleHPFailure?
    func record(_ failure: AppleHPFailure) {
        lock.lock(); defer { lock.unlock() }
        if stored == nil { stored = failure }
    }
    var value: AppleHPFailure? {
        lock.lock(); defer { lock.unlock() }
        return stored
    }
}
