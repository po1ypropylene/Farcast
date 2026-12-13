import AppKit
import SwiftData
import SwiftUI

@main struct FarcastApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var workspace = Workspace()
    @StateObject private var updates = SoftwareUpdates()
    @AppStorage("appearance") private var appearance = "System"
    init() {
        if ProcessInfo.processInfo.arguments.contains("--verify-bundle-launch") {
            print("Farcast loader check passed")
            exit(EXIT_SUCCESS)
        }
        if ProcessInfo.processInfo.arguments.contains("--verify-rsync") {
            exit(RsyncDiscovery.verifyBundled() ? EXIT_SUCCESS : EXIT_FAILURE)
        }
        if ProcessInfo.processInfo.arguments.contains("--verify-wireguard-helper") {
            exit(WireGuardBundleProbe.run() ? EXIT_SUCCESS : EXIT_FAILURE)
        }
        if ProcessInfo.processInfo.arguments.contains("--verify-ssh-listener") {
            let success = FCSSHClient.verifyForwardingListener()
            print(
                success ? "Farcast sandboxed SSH listener check passed" : "Farcast sandboxed SSH listener check failed")
            exit(success ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }
    var body: some Scene {
        Window("Farcast", id: "workspace") {
            ConnectionStorageWorkspace(workspace: workspace) {
                delegate.workspace = workspace
                updates.start(workspace: workspace)
                ScreenshotShortcut.install(workspace: workspace)
            }.preferredColorScheme(appearance == "Dark" ? .dark : appearance == "Light" ? .light : nil)
        }.defaultSize(width: 1280, height: 820)
            .commands {
                SidebarCommands()
                KeepAwakeCommands()
                CommandGroup(after: .appInfo) {
                    Button("Check for Updates…") { updates.check() }.disabled(!updates.canCheck)
                }
                CommandGroup(replacing: .newItem) {
                    Button("New Connection…") {
                        workspace.editor = EditorRequest(draft: ConnectionDraft(), mode: .create)
                    }.keyboardShortcut("n")
                    Button("Quick Connect…") {
                        workspace.editor = EditorRequest(draft: ConnectionDraft(), mode: .quick)
                    }.keyboardShortcut("k")
                }
                CommandGroup(replacing: .saveItem) {
                    Button("VPN Connections…") { workspace.showWireGuard = true }
                    Divider()
                    Button("Import Test Servers…") { workspace.chooseTestServerFile() }
                    Button("Import Connections…") { workspace.showLibraryImport = true }
                        .keyboardShortcut("i", modifiers: [.command, .shift])
                        .disabled(!workspace.sessions.isEmpty)
                }
                CommandGroup(replacing: .textEditing) {
                    if let session = workspace.activeSession {
                        FindInTerminalCommandButton(session: session)
                    } else {
                        Button("Find in Terminal…") {}.keyboardShortcut("f").disabled(true)
                    }
                }
                CommandMenu("Session") {
                    if let session = workspace.activeSession {
                        SessionMenuItems(session: session, workspace: workspace)
                    } else {
                        Text("No active session")
                    }
                    Divider()
                    Button("Disconnect All") { workspace.requestDisconnectAll() }
                        .keyboardShortcut("d", modifiers: [.command, .option, .shift])
                        .disabled(!workspace.sessions.contains { $0.state.active })
                }
            }
        Settings { AppSettings(updateSettings: AnyView(UpdateSettings(updates: updates))) }
    }
}

private struct FindInTerminalCommandButton: View {
    @ObservedObject var session: RemoteSession
    var body: some View {
        Button("Find in Terminal…") {
            guard session.terminalAvailable else { return }
            session.terminal?.find()
        }.keyboardShortcut("f").disabled(!session.showsTerminalTools)
    }
}

// Session publishing updates menu availability even when the selected tab stays the same.
private struct SessionMenuItems: View {
    @ObservedObject var session: RemoteSession
    @ObservedObject var workspace: Workspace
    var body: some View {
        Group {
            ScreenshotMenuItems(session: session, shortcuts: true)
            Divider()
            Button("Reconnect") {
                workspace.requestReconnect(session)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            Button("Disconnect") {
                workspace.requestDisconnect(session)
            }.keyboardShortcut("d", modifiers: [.command, .shift]).disabled(
                session.state.active != true)
            Button("Close Session") {
                workspace.requestClose(session)
            }
            .keyboardShortcut("w")
            Divider()
            ForEach(SSHWorkspaceMode.allCases) { mode in
                Button(mode == .split ? "Split View" : mode.rawValue) {
                    session.sshMode = mode
                }
                .keyboardShortcut(
                    mode == .terminal ? "1" : mode == .files ? "2" : mode == .split ? "3" : "4",
                    modifiers: [.command, .option]
                )
                .disabled(
                    session.profile.kind != .ssh || !session.supports(mode)
                )
            }
            Button("Increase Terminal Zoom") { session.zoomTerminal(1) }.keyboardShortcut(
                "+", modifiers: [.command]
            )
            .disabled(!session.showsTerminalTools)
            Button("Decrease Terminal Zoom") { session.zoomTerminal(-1) }.keyboardShortcut(
                "-", modifiers: [.command]
            )
            .disabled(!session.showsTerminalTools)
            Button("Reset Terminal Zoom") { session.resetTerminalZoom() }.keyboardShortcut(
                "0", modifiers: [.command]
            )
            .disabled(!session.showsTerminalTools)
            Divider()
            Button("Send Ctrl+Alt+Delete") { session.controlAltDelete() }.disabled(
                !session.profile.kind.isDesktop
                    || session.state != .connected)
            Button("Paste Text from Clipboard") { session.pasteTextFromClipboard() }
                .disabled(
                    session.profile.kind != .vnc
                        || session.state != .connected)
            Button("Cancel Typing") { session.cancelVNCTyping() }
                .disabled(session.vncTyping != true)
            Divider()
            Button("Full Screen") { workspace.toggleSessionFullScreen() }
                .keyboardShortcut("f", modifiers: [.command, .control]).disabled(
                    session.profile.kind.isDesktop && session.state != .connected)
            Button(workspace.focusedDetachedSlot == nil ? "Pop Out Session" : "Return to Workspace") {
                workspace.popOutActiveSession()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Connection Details") { workspace.toggleInspector() }.keyboardShortcut(
                "i", modifiers: [.command, .option])

        }
    }
}
