import SwiftUI
import UIKit
import Observation

private final class UIKitBackgroundTaskScheduler: SessionBackgroundTaskScheduling {
    private var taskID: UIBackgroundTaskIdentifier = .invalid
    func beginBackgroundTask(named name: String, expirationHandler: @escaping @Sendable () -> Void) -> Bool {
        taskID = UIApplication.shared.beginBackgroundTask(withName: name, expirationHandler: expirationHandler)
        return taskID != .invalid
    }
    func endBackgroundTask() {
        guard taskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(taskID)
        taskID = .invalid
    }
}

struct ContentView: View {
    @AppStorage(YonderConnectionMode.storageKey) private var storedConnectionMode = YonderConnectionMode.standard.rawValue
    @AppStorage("deskpadColorQuality") private var colorQuality = VNCColorQuality.lowLatency
    @AppStorage("deskpadScrollSensitivity") private var scrollSensitivity = RemoteScrollSensitivity.double
    @State private var store = ConnectionStore()
    @State private var editingConnection: SavedConnection?
    @State private var isAddingConnection = false
    @State private var connectingTo: SavedConnection?
    @State private var deletingConnection: SavedConnection?
    @State private var message: UserMessage?

    var body: some View {
        NavigationStack {
            Group {
                if store.connections.isEmpty {
                    VStack {
                        if let error = store.loadError {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                                .padding()
                        }
                        ContentUnavailableView {
                            Label("No Connections", systemImage: "display")
                        } description: {
                            Text("Add a VNC server to connect to a remote desktop.")
                        } actions: {
                            Button("Add Server", systemImage: "plus") {
                                isAddingConnection = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    List {
                        if let loadError = store.loadError {
                            Label(loadError, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                        ForEach(store.connections) { connection in
                            ConnectionRow(connection: connection) {
                                connectingTo = connection
                            } edit: {
                                editingConnection = connection
                            } delete: {
                                deletingConnection = connection
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Yonder")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ConnectionModeSettings()
                            ColorQualityPicker(selection: $colorQuality)
                                .disabled(YonderConnectionMode.restored(from: storedConnectionMode).usesHighPerformance)
                        Divider()
                        ScrollSensitivityPicker(selection: $scrollSensitivity)
                    } label: {
                        Label("Display and Scrolling", systemImage: "speedometer")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAddingConnection = true
                    } label: {
                        Label("Add Server", systemImage: "plus")
                    }
                    .accessibilityHint("Enter details for a new VNC connection.")
                }
            }
            .sheet(isPresented: $isAddingConnection) {
                ConnectionEditor(store: store, connection: nil)
            }
            .sheet(item: $editingConnection) { connection in
                ConnectionEditor(store: store, connection: connection)
            }
            .fullScreenCover(item: $connectingTo) { connection in
                SessionView(connection: connection, store: store)
            }
            .confirmationDialog(
                "Delete this connection?",
                isPresented: Binding(
                    get: { deletingConnection != nil },
                    set: { if !$0 { deletingConnection = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    guard let deletingConnection else { return }
                    do {
                        try store.delete(deletingConnection)
                    } catch {
                        message = UserMessage(text: "Couldn't delete the connection: \(error.localizedDescription)")
                    }
                    self.deletingConnection = nil
                }
                Button("Cancel", role: .cancel) { deletingConnection = nil }
            }
            .alert(item: $message) { item in
                Alert(
                    title: Text("Yonder"),
                    message: Text(item.text),
                    dismissButton: .default(Text("OK"))
                )
            }
        }
    }
}

private struct ConnectionRow: View {
    let connection: SavedConnection
    let connect: () -> Void
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "desktopcomputer")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 42, height: 42)
                .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 4) {
                Text(connection.displayName)
                    .font(.headline)
                Text(verbatim: "\(connection.host):\(connection.port)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let date = connection.lastConnected {
                    Text("Last connected \(date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 8)
            Button(action: connect) {
                Label("Connect", systemImage: "arrow.up.right")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("Connect to \(connection.displayName)")
        }
        .padding(.vertical, 5)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive, action: delete) {
                Label("Delete", systemImage: "trash")
            }
            Button(action: edit) {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .contextMenu {
            Button(action: connect) { Label("Connect", systemImage: "arrow.up.right") }
            Button(action: edit) { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive, action: delete) { Label("Delete", systemImage: "trash") }
        }
    }
}

private struct ConnectionEditor: View {
    @Environment(\.dismiss) private var dismiss
    let store: ConnectionStore
    let connection: SavedConnection?
    @State private var message: UserMessage?

    @State private var name = ""
    @State private var host = ""
    @State private var port = "5900"
    @State private var username = ""
    @State private var password = ""
    @State private var hasExistingPassword = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    TextField("Display Name (Optional)", text: $name)
                        .textContentType(.nickname)
                    TextField("Host Name or IP Address", text: $host)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .textContentType(.URL)
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                }
                Section("Login") {
                    TextField("Mac User Name", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                    SecureField(hasExistingPassword ? "New Mac Password (Leave Blank to Keep)" : "Mac Password", text: $password)
                        .textContentType(.password)
                    Text("macOS Screen Sharing uses Apple Diffie–Hellman authentication, which needs your Mac user name and password. Screen data isn't encrypted after login, so only connect over a network you trust.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(connection == nil ? "Add Connection" : "Edit Connection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .alert(item: $message) { item in
                Alert(title: Text("Yonder"), message: Text(item.text), dismissButton: .default(Text("OK")))
            }
            .task {
                guard let connection else { return }
                name = connection.name
                host = connection.host
                port = String(connection.port)
                username = connection.username
                do {
                    hasExistingPassword = try store.hasPassword(for: connection)
                } catch {
                    message = UserMessage(text: "Couldn't read the Keychain credentials: \(error.localizedDescription)")
                }
            }
        }
    }

    private func save() {
        do {
            let parsedPort = try ConnectionStore.parsePort(port)
            let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
            try ConnectionStore.validate(host: trimmedHost, port: parsedPort)
            let saved = SavedConnection(
                id: connection?.id ?? UUID(),
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                host: trimmedHost,
                port: parsedPort,
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                lastConnected: connection?.lastConnected
            )
            try store.save(saved, newPassword: password.isEmpty ? nil : password)
            dismiss()
        } catch {
            message = UserMessage(text: "Couldn't save the connection: \(error.localizedDescription)")
        }
    }
}

private struct SessionView: View {
    @AppStorage(YonderConnectionMode.storageKey) private var storedConnectionMode = YonderConnectionMode.standard.rawValue
    @AppStorage("deskpadColorQuality") private var colorQuality = VNCColorQuality.lowLatency
    @AppStorage("deskpadScrollSensitivity") private var scrollSensitivity = RemoteScrollSensitivity.double
    @Environment(\.dismiss) private var dismiss
    @State private var session = VNCSessionModel(backgroundScheduler: UIKitBackgroundTaskScheduler())
    @State private var keyboardController = RemoteKeyboardController()
    @State private var didStart = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var warning: UserMessage?
    @State private var password: String?

    let connection: SavedConnection
    let store: ConnectionStore

    var body: some View {
        NavigationStack {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    if let error = session.clipboardError {
                        Label(error, systemImage: "doc.on.clipboard")
                            .font(.footnote).foregroundStyle(.orange).padding(8)
                    }
                    if case .failed = session.state {
                        Label(session.state.title, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                    }
                    if session.screenWidth > 0, session.screenHeight > 0,
                       (session.highPerformancePlayback != nil || session.framebuffer.count == session.screenWidth * session.screenHeight * 4) {
                        RemoteDesktopSurface(controller: keyboardController, framebuffer: session.framebuffer,
                            framebufferRevision: session.framebufferRevision,
                            size: CGSize(width: session.screenWidth, height: session.screenHeight),
                            remoteCursor: session.remoteCursor,
                            playback: session.highPerformancePlayback,
                            scrollSensitivity: scrollSensitivity,
                            onKey: { session.sendKey(keysym: $0, pressed: $1) },
                            onPointer: { point, mask in session.sendPointer(x: Int(point.x), y: Int(point.y), buttonMask: mask) })
                            .background(.black)
                            .accessibilityLabel("Remote desktop. Scroll with two fingers, pan with three fingers, pinch to zoom.")
                    } else {
                        ContentUnavailableView {
                            Label(session.state.title, systemImage: session.stateIcon)
                        } description: {
                            Text(sessionDescription)
                        } actions: {
                            if session.state == .ended {
                                Button("Reconnect") { session.connect(to: connection, password: password, colorQuality: colorQuality, connectionMode: .restored(from: storedConnectionMode)) }
                                    .buttonStyle(.borderedProminent)
                            } else if case .failed = session.state {
                                Button("Try Again") { session.connect(to: connection, password: password, colorQuality: colorQuality, connectionMode: .restored(from: storedConnectionMode)) }
                                    .buttonStyle(.borderedProminent)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }

            }
            .ignoresSafeArea(.keyboard)
            .navigationTitle(connection.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        keyboardController.dismiss()
                        session.disconnect()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if case .connected = session.state {
                        Text("iPad · \(keyboardController.inputLanguageLabel)")
                            .font(.subheadline.monospacedDigit())
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityLabel("iPad input language: \(keyboardController.inputLanguageLabel)")
                            .accessibilityHint("Shows the language selected on the iPad keyboard, not on the remote Mac.")
                        Button {
                            if keyboardController.isFocused {
                                keyboardController.dismiss()
                            } else {
                                keyboardController.focus()
                            }
                        } label: {
                            Label(
                                keyboardController.isFocused ? "Hide Keyboard" : "Keyboard",
                                systemImage: keyboardController.isFocused
                                    ? "keyboard.chevron.compact.down"
                                    : "keyboard"
                            )
                        }
                        .accessibilityHint("Sends text and key presses to the Mac.")
                        Menu {
                            PasteButton(payloadType: String.self) { strings in
                                if let text = strings.first { session.sendClipboard(text: text) }
                            }
                            Button("Copy Remote Clipboard") {
                                if let text = session.receivedClipboard { UIPasteboard.general.string = text }
                            }.disabled(session.receivedClipboard == nil)
                            Text("The clipboard supports Latin-1 text up to 1 MiB.")
                        } label: { Label("Clipboard", systemImage: "doc.on.clipboard") }
                        Menu {
                            ConnectionModeSettings()
                            ColorQualityPicker(selection: $colorQuality)
                                .disabled(YonderConnectionMode.restored(from: storedConnectionMode).usesHighPerformance)
                            if session.usingCompatibleColor {
                                Text("Yonder detected a black screen and switched to compatible color. This can use more data.")
                            }
                            Text("Changing the mode reconnects.")
                            Divider()
                            ScrollSensitivityPicker(selection: $scrollSensitivity)
                            Divider()
                            Button("Fit to Screen") { keyboardController.inputView?.resetViewport() }
                            Button("Actual Size") { keyboardController.inputView?.actualSize() }
                            Button("Reset Zoom and Position") { keyboardController.inputView?.resetViewport() }
                            Text("Pinch to zoom · Three-finger pan")
                            Text("Two-finger scroll · Two-finger tap to right-click")
                        } label: { Label("View", systemImage: "arrow.up.left.and.arrow.down.right") }
                        if session.usingCompatibleColor {
                            Text("Compatible Color")
                                .font(.caption)
                                .accessibilityLabel("Connected with compatible color to fix a black screen")
                        }
                        Text("\(session.screenWidth) × \(session.screenHeight)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .task {
                guard !didStart else { return }
                didStart = true
                do {
                    password = try store.password(for: connection)
                    session.connect(to: connection, password: password, colorQuality: colorQuality, connectionMode: .restored(from: storedConnectionMode))
                } catch {
                    session.reportError("Couldn't read the saved VNC password: \(error.localizedDescription)")
                }
            }
            .onChange(of: storedConnectionMode) { _, _ in
                keyboardController.dismiss()
                session.connect(to: connection, password: password, colorQuality: colorQuality, connectionMode: .restored(from: storedConnectionMode))
            }
            .onChange(of: colorQuality) { _, _ in
                keyboardController.dismiss()
                session.connect(to: connection, password: password, colorQuality: colorQuality, connectionMode: .restored(from: storedConnectionMode))
            }
            .onChange(of: session.state) { _, newState in
                switch newState {
                case .ended, .failed, .disconnected, .paused, .reconnecting: keyboardController.dismiss()
                default: break
                }
                if case .connected = newState {
                    do {
                        try store.markConnected(connection)
                    } catch {
                        warning = UserMessage(text: "Connected, but couldn't save the last connection time: \(error.localizedDescription)")
                    }
                }
            }
            .alert(item: $warning) { item in
                Alert(title: Text("Yonder"), message: Text(item.text), dismissButton: .default(Text("OK")))
            }
            .alert("Trust This Mac?", isPresented: Binding(
                get: { session.hpTrustChallenge != nil },
                set: { if !$0 { session.answerHPTrust(false) } }
            ), presenting: session.hpTrustChallenge) { _ in
                Button("Cancel", role: .cancel) { session.answerHPTrust(false) }
                Button("Trust") { session.answerHPTrust(true) }
            } message: { challenge in
                Text("This is your first High Performance connection to this server. Check that it's the right Mac.\n\(challenge.host):\(String(challenge.port))\nSHA-256: \(challenge.fingerprint)")
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { keyboardController.inputView?.releaseAllKeys(); keyboardController.dismiss() }
                switch phase {
                case .active: session.sceneActive()
                case .inactive: session.sceneInactive()
                case .background: session.sceneBackground()
                @unknown default: session.sceneInactive()
                }
            }
            .onDisappear {
                keyboardController.dismiss()
                if scenePhase == .active { session.disconnect() }
            }
        }
    }

    private var sessionDescription: String {
        switch session.state {
        case .failed(let message): message
        case .ended: "Screen Sharing may have stopped, or the network dropped. Check Screen Sharing and the network on your Mac, then reconnect."
        case .connecting, .handshaking, .authenticating, .initializing: "Waiting for the server to respond."
        case .connected: "Waiting for the first screen update."
        case .disconnected: "Disconnected."
        case .paused: "Yonder reconnects when you come back to the app. Tap Close to cancel."
        case .reconnecting: "Restoring the network connection. Tap Close to cancel."
        }
    }


}

private extension VNCSessionModel {
    var stateIcon: String {
        switch state {
        case .failed: "exclamationmark.triangle"
        case .connecting, .handshaking, .authenticating, .initializing: "network"
        case .connected: "display"
        case .disconnected, .ended: "wifi.slash"
        case .paused: "pause.circle"
        case .reconnecting: "arrow.clockwise"
        }
    }

}

private struct UserMessage: Identifiable {
    let id = UUID()
    let text: String
}

@Observable
@MainActor
private final class RemoteKeyboardController {
    fileprivate weak var inputView: RemoteDesktopUIView?
    fileprivate var isFocused = false
    fileprivate var inputLanguage: String?
    var inputLanguageLabel: String {
        guard let inputLanguage, !inputLanguage.isEmpty else { return "Unknown" }
        let base = inputLanguage.replacingOccurrences(of: "_", with: "-").split(separator: "-").first.map(String.init)
        switch base {
        case "ko": return "Korean"
        case "en": return "English"
        case "emoji": return "Emoji"
        default: return Locale.current.localizedString(forIdentifier: inputLanguage) ?? inputLanguage
        }
    }
    func focus() { inputView?.toggleVirtualKeyboard() }
    func dismiss() { _ = inputView?.resignFirstResponder() }
}

private struct RemoteDesktopSurface: UIViewRepresentable {
    let controller: RemoteKeyboardController
    let framebuffer: Data
    let framebufferRevision: UInt64
    let size: CGSize
    let remoteCursor: RFBCursorShape?
    let playback: HighPerformancePlayback?
    let scrollSensitivity: RemoteScrollSensitivity
    let onKey: (UInt32, Bool) -> Void
    let onPointer: (CGPoint, UInt8) -> Void
    final class Coordinator {
        var framebufferRevision: UInt64?
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> RemoteDesktopUIView {
        let view = RemoteDesktopUIView()
        view.onFocusChanged = { [weak controller] in controller?.isFocused = $0 }
        view.onInputLanguageChanged = { [weak controller] in
            if controller?.inputLanguage != $0 { controller?.inputLanguage = $0 }
        }
        updateUIView(view, context: context)
        return view
    }
    func updateUIView(_ view: RemoteDesktopUIView, context: Context) {
        if context.coordinator.framebufferRevision != framebufferRevision {
            view.desktopImage = makeImage()
            context.coordinator.framebufferRevision = framebufferRevision
        }
        view.videoLayer = playback?.videoLayer
        view.desktopSize = size
        view.remoteCursor = remoteCursor
        view.scrollSensitivity = scrollSensitivity
        view.onKey = onKey
        view.onPointer = onPointer
        controller.inputView = view
    }
    private func makeImage() -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0, framebuffer.count == width * height * 4,
              let provider = CGDataProvider(data: framebuffer as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    static func dismantleUIView(_ view: RemoteDesktopUIView, coordinator: Coordinator) {
        view.releaseAllKeys()
        _ = view.resignFirstResponder()
    }
}


private struct ColorQualityPicker: View {
    @Binding var selection: VNCColorQuality

    var body: some View {
        Picker("Display Mode", selection: $selection) {
            ForEach(VNCColorQuality.allCases, id: \.self) { quality in
                Text(quality.title).tag(quality)
            }
        }
        Text(selection.detail)
    }
}

private extension VNCColorQuality {
    var title: String {
        switch self {
        case .lowLatency: "Low Latency"
        case .fullColor: "Lossless"
        }
    }

    var detail: String {
        switch self {
        case .lowLatency: "Lowers color precision so the screen responds faster. Photos and gradients may look different, and a slow network can still add lag."
        case .fullColor: "Sends the screen with no color loss. Large screen changes can use more data and add lag."
        }
    }
}

private struct ScrollSensitivityPicker: View {
    @Binding var selection: RemoteScrollSensitivity

    var body: some View {
        Picker("Scroll Speed", selection: $selection) {
            ForEach(RemoteScrollSensitivity.allCases, id: \.self) { sensitivity in
                Text(sensitivity.title).tag(sensitivity)
            }
        }
        Text("Applies right away to two-finger, trackpad and mouse wheel scrolling.")
    }
}
