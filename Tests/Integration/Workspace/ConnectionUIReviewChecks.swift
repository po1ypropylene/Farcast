import AppKit
import ApplicationServices
import SwiftData
import SwiftUI

@MainActor private final class TunnelFormFixture: ObservableObject {
    @Published var rules = [SSHForwardingRule.newRule()]
    @Published var unavailable = false
    @Published var visibleIssues: Set<UUID> = []
    @Published var visited: [UUID: Set<SSHForwardingField>] = [:]
    @Published var submitted = false
}

private struct TunnelFormHost: View {
    @ObservedObject var fixture: TunnelFormFixture
    var body: some View {
        VStack {
            ScrollView {
                SSHForwardingEditor(
                    rules: $fixture.rules, unavailable: $fixture.unavailable,
                    server: "fixture.invalid", submitted: fixture.submitted,
                    visibleIssues: $fixture.visibleIssues, visitedFields: $fixture.visited)
            }
            Button("Validate") { fixture.submitted = true }
        }.padding(24).frame(width: 540, height: 600).buttonStyle(.bordered)
    }
}

/// Owned windows, in-memory profiles and fake credentials only. No user app state or clipboard.
@main struct ConnectionUIReviewChecks {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        Task { @MainActor in
            do {
                try await runChecks()
                exit(0)
            } catch {
                print("Synthetic UI checks failed: \(error)")
                exit(1)
            }
        }
        app.run()
    }
    @MainActor static func runChecks() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let suite = "com.peterpo.farcast.ui-review-tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let workspace = Workspace(loadCredential: { _ in nil }, defaults: defaults)
        let container = try ModelContainer(
            for: SavedConnection.self, ConnectionFolder.self, SavedWireGuard.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        workspace.modelContext = container.mainContext
        var window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 600),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Farcast synthetic UI checks"
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate()
        defer { window.close() }
        func settle() {
            let until = Date().addingTimeInterval(0.3)
            while Date() < until { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            window.contentView?.layoutSubtreeIfNeeded()
        }
        func attribute(_ node: NSObject, _ name: String) -> Any? {
            let selector = NSSelectorFromString(name)
            guard node.responds(to: selector) else { return nil }
            return node.perform(selector)?.takeUnretainedValue()
        }
        func nodes(_ object: Any) -> [NSObject] {
            guard let node = object as? NSObject else { return [] }
            return [node] + ((attribute(node, "accessibilityChildren") as? [Any]) ?? []).flatMap { nodes($0) }
        }
        let accessibilityApp = AXUIElementCreateApplication(getpid())
        AXUIElementSetAttributeValue(accessibilityApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(accessibilityApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        func labels() -> [String] {
            nodes(window).compactMap {
                attribute($0, "accessibilityLabel") as? String ?? attribute($0, "accessibilityValue") as? String
            }
        }
        func frame(_ label: String) -> NSRect {
            let node = nodes(window).first {
                attribute($0, "accessibilityLabel") as? String == label
                    || attribute($0, "accessibilityValue") as? String == label
            }!
            let selector = NSSelectorFromString("accessibilityFrame")
            typealias Frame = @convention(c) (AnyObject, Selector) -> NSRect
            return unsafeBitCast(node.method(for: selector), to: Frame.self)(node, selector)
        }
        func press(_ label: String, at line: Int = #line) {
            guard let button = nodes(window).first(where: { attribute($0, "accessibilityLabel") as? String == label })
            else {
                print("Synthetic AX labels: \(labels())")
                fflush(stdout)
                preconditionFailure("Missing synthetic control: \(label)")
            }
            let selector = NSSelectorFromString("accessibilityPerformPress")
            precondition(button.responds(to: selector))
            typealias Press = @convention(c) (AnyObject, Selector) -> Bool
            let perform = unsafeBitCast(button.method(for: selector), to: Press.self)
            precondition(perform(button, selector), "Control could not be activated: \(label) at \(line)")
            settle()
        }
        func focus(_ label: String) {
            guard
                let field = nodes(window).first(where: {
                    attribute($0, "accessibilityLabel") as? String == label
                        && attribute($0, "accessibilityRole") as? String == "AXTextField"
                })
            else { preconditionFailure("Missing synthetic field: \(label)") }
            let selector = NSSelectorFromString("setAccessibilityFocused:")
            precondition(field.responds(to: selector))
            typealias Focus = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(field.method(for: selector), to: Focus.self)(field, selector, true)
            settle()
        }
        func setText(_ label: String, _ value: String) {
            guard
                let field = nodes(window).first(where: {
                    attribute($0, "accessibilityLabel") as? String == label
                        && attribute($0, "accessibilityRole") as? String == "AXTextField"
                })
            else { preconditionFailure("Missing synthetic field: \(label)") }
            let selector = NSSelectorFromString("setAccessibilityValue:")
            precondition(field.responds(to: selector))
            typealias SetValue = @convention(c) (AnyObject, Selector, NSString) -> Void
            unsafeBitCast(field.method(for: selector), to: SetValue.self)(field, selector, value as NSString)
            settle()
        }
        func typeText(_ label: String, _ value: String) {
            focus(label)
            guard let editor = window.firstResponder as? NSTextView else {
                preconditionFailure("Expected a field editor for " + label)
            }
            editor.selectAll(nil)
            editor.insertText(value, replacementRange: editor.selectedRange())
            window.makeFirstResponder(nil)
            settle()
        }
        func snapshot(_ name: String) throws {
            guard CommandLine.arguments.count > 1,
                ProcessInfo.processInfo.environment["FARCAST_UI_REVIEW"] == "1"
            else { return }
            if let scene = ProcessInfo.processInfo.environment["FARCAST_UI_REVIEW_SCENE"], !name.hasPrefix(scene) {
                return
            }
            print("REVIEW \(name) | \(Bundle.main.bundlePath)")
            fflush(stdout)
            let marker = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("continue")
            let deadline = Date().addingTimeInterval(120)
            while !FileManager.default.fileExists(atPath: marker.path) && Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            try? FileManager.default.removeItem(at: marker)
        }
        for scheme in [ColorScheme.light, .dark] {
            window.contentView = NSHostingView(
                rootView: ConnectionEditor(
                    workspace: workspace,
                    request: EditorRequest(draft: ConnectionDraft(), mode: .create), loadCredential: { _ in nil }
                )
                .modelContainer(container).preferredColorScheme(scheme))
            settle()
            precondition(
                !labels().contains {
                    $0.contains("Enter a host") || $0.contains("invalid settings") || $0.contains("issue in")
                        || $0.contains("issues in")
                })
            try snapshot("new-connection-\(scheme)")
            if scheme == .light {
                focus("Address")
                focus("Port")
                precondition(
                    labels().contains { $0.contains("Enter a host name") }, "Skipping Address must reveal validation")
            }
            press("Save")
            precondition(labels().contains { $0.contains("Enter a host name") })
            precondition(labels().contains { $0.contains("in General") })
            setText("Address", "ssh://fixture.invalid")
            press("Save")
            let name = nodes(window).first {
                attribute($0, "accessibilityLabel") as? String == "Name"
                    && attribute($0, "accessibilityRole") as? String == "AXTextField"
            }!
            precondition(
                (attribute(name, "accessibilityValue") as? String ?? "").isEmpty,
                "An invalid Save must not fill the default connection name")
            try snapshot("connection-validation-\(scheme)")
        }
        print(
            "PASS new connection opens quietly; skipping Address or Save reveals inline hostname validation in light/dark"
        )
        var vncDraft = ConnectionDraft()
        vncDraft.kind = .vnc
        window.contentView = NSHostingView(
            rootView: ConnectionEditor(
                workspace: workspace,
                request: EditorRequest(draft: vncDraft, mode: .create), loadCredential: { _ in nil }
            )
            .modelContainer(container))
        settle()
        let classicCaption =
            "Classic VNC uses the first 8 Latin-1 password bytes and does not encrypt the desktop. Use WireGuard on untrusted networks. VeNCrypt X509 modes use verified TLS."
        let macCaption =
            "Use a Mac account username and password. One virtual display may blank the Mac’s physical display while connected."
        precondition(frame(classicCaption).height > 32, "Classic VNC guidance needs more than two lines")
        press("Remote desktop is a Mac")
        precondition(frame(macCaption).height > 32, "Mac VNC guidance needs more than two lines")
        try snapshot("mac-vnc-guidance")
        print("PASS switching VNC modes gives the guidance room to wrap")
        window.contentView = NSHostingView(
            rootView: ConnectionEditor(
                workspace: workspace,
                request: EditorRequest(draft: ConnectionDraft(), mode: .quick), loadCredential: { _ in nil }
            )
            .modelContainer(container).preferredColorScheme(.dark))
        settle()
        precondition(!labels().contains { $0.contains("Enter a host") || $0.contains("invalid settings") })
        setText("Quick address", "rdp://fixture-user@fixture.invalid:22")
        press("Use")
        let port = nodes(window).first {
            attribute($0, "accessibilityLabel") as? String == "Port"
                && attribute($0, "accessibilityRole") as? String == "AXTextField"
        }!
        precondition(
            String(describing: attribute(port, "accessibilityValue")!) == "22",
            "Quick address must preserve an explicit port across protocol changes")
        let address = nodes(window).first {
            attribute($0, "accessibilityLabel") as? String == "Address"
                && attribute($0, "accessibilityRole") as? String == "AXTextField"
        }!
        precondition(attribute(address, "accessibilityValue") as? String == "fixture.invalid")
        for scheme in ["ftp", "ftps"] {
            typeText("Quick address", "\(scheme)://fixture-user@fixture.invalid:2121")
            press("Use")
            precondition(labels().contains("Use TLS (FTPS)"), "Missing TLS option in synthetic editor: \(labels())")
            precondition(labels().contains { $0.contains("plain text") } == (scheme == "ftp"))
        }
        print("PASS Quick Connect opens quietly and URL Use preserves explicit nonstandard protocol ports")
        for scheme in [ColorScheme.light, .dark] {
            let fixture = TunnelFormFixture()
            window.contentView = NSHostingView(rootView: TunnelFormHost(fixture: fixture).preferredColorScheme(scheme))
            settle()
            precondition(fixture.visibleIssues.isEmpty)
            precondition(
                !labels().contains {
                    $0.contains("Enter a tunnel destination") || $0.contains("Enter a destination port")
                })
            try snapshot("new-tunnel-\(scheme)")
            press("Validate")
            precondition(fixture.visibleIssues.count == 1)
            precondition(labels().filter { $0.contains("Enter a destination port") }.count == 1)
            fixture.rules[0].kind = .socks
            settle()
            precondition(fixture.visibleIssues.isEmpty)
            try snapshot("socks-editor-\(scheme)")
        }
        print(
            "PASS fresh tunnel placeholders defer validation; inline errors occur once; SOCKS hides irrelevant fields")
        var longDraft = ConnectionDraft()
        longDraft.host = "fixture.invalid"
        longDraft.username = "fixture"
        longDraft.forwardingRules = (0..<15).map { _ in SSHForwardingRule(kind: .socks) } + [.newRule()]
        window.contentView = NSHostingView(
            rootView: ConnectionEditor(
                workspace: workspace,
                request: EditorRequest(draft: longDraft, mode: .edit), loadCredential: { _ in nil }
            )
            .modelContainer(container).preferredColorScheme(.dark))
        settle()
        press("Files")
        press("Compress data during rsync transfers")
        press("General")
        press("Save")
        let rectangle = frame("Destination host")
        try snapshot("long-tunnel-validation")
        precondition(
            rectangle.height > 0 && rectangle.minY >= window.frame.minY && rectangle.maxY <= window.frame.maxY,
            "Validation must reveal the invalid field in a long tunnel list")
        print("PASS validation scrolls to the invalid tunnel in a 16-rule editor")
        var stoppedRule = SSHForwardingRule(kind: .socks)
        stoppedRule.enabled = false
        var savedDraft = ConnectionDraft()
        savedDraft.name = "Synthetic SSH"
        savedDraft.host = "fixture.invalid"
        savedDraft.username = "fixture"
        savedDraft.forwardingRules = [stoppedRule]
        let saved = SavedConnection(draft: savedDraft)
        container.mainContext.insert(saved)
        try container.mainContext.save()
        for scheme in [ColorScheme.light, .dark] {
            for width in [CGFloat(560), 900, 2500] {
                window.setContentSize(NSSize(width: width, height: 700))
                let empty = SSHForwardingController(rules: [])
                window.contentView = NSHostingView(
                    rootView: SSHForwardingView(controller: empty, connected: true)
                        .modelContainer(container).preferredColorScheme(scheme))
                settle()
                precondition(!labels().contains("Edit saved tunnels…"))
                for kind in SSHForwardingKind.allCases { precondition(labels().contains(kind.title)) }
                let title = frame("Tunnels")
                let emptyLabel = frame("No tunnels")
                let pane = window.convertToScreen(window.contentView!.bounds)
                precondition(abs(emptyLabel.midX - pane.midX) < 2, "Empty card must be centered in its pane")
                precondition(abs(title.minX - (pane.minX + max(24, (pane.width - 720) / 2))) < 2)
                try snapshot("tunnels-empty-\(scheme)-\(Int(width))")
                let populated = SSHForwardingController(rules: [stoppedRule])
                window.contentView = NSHostingView(
                    rootView: SSHForwardingView(
                        controller: populated, connected: true,
                        profileID: saved.id, server: "fixture.invalid", editSaved: {}
                    )
                    .modelContainer(container).preferredColorScheme(scheme))
                settle()
                precondition(labels().contains("Stopped") && labels().contains("Start"))
                precondition(labels().contains("Edit saved tunnels…") && !labels().contains("No tunnels"))
                let populatedTitle = frame("Tunnels")
                precondition(
                    abs(title.minX - populatedTitle.minX) < 1 && abs(title.minY - populatedTitle.minY) < 1,
                    "Header must not move between empty and populated states")
                try snapshot("tunnels-stopped-\(scheme)-\(Int(width))")
            }
        }
        print("PASS centered empty/stopped tunnel layouts and stable headers at narrow/wide sizes in light/dark")
        window.setContentSize(NSSize(width: 900, height: 700))
        window.contentView = NSHostingView(
            rootView: SSHForwardingView(controller: SSHForwardingController(rules: []), connected: true)
                .modelContainer(container).preferredColorScheme(.dark))
        settle()
        // Open each actual template button and verify the preselected type in its editor.
        for kind in SSHForwardingKind.allCases {
            press(kind.title)
            guard let sheet = window.attachedSheet else { preconditionFailure("Template must open editor") }
            let sheetNodes = nodes(sheet)
            let values = sheetNodes.compactMap { attribute($0, "accessibilityValue") as? String }
            precondition(values.contains(kind.title), "Template must preselect its tunnel kind")
            window.endSheet(sheet)
            sheet.close()
            // Recreate the host so dismissal is not dependent on the test's AppKit sheet teardown.
            window.contentView = NSHostingView(
                rootView: SSHForwardingView(controller: SSHForwardingController(rules: []), connected: true)
                    .modelContainer(container))
            settle()
        }
        let session = RemoteSession(profile: savedDraft, workspace: workspace)
        session.state = .connected
        workspace.sessions = [session]
        workspace.selectedSessionID = session.id
        for mode in SSHWorkspaceMode.allCases {
            session.sshMode = mode
            precondition(session.showsTerminalTools == (mode == .terminal || mode == .split))
        }
        session.sshMode = .tunnels
        precondition(NSImage(systemSymbolName: "macwindow.on.rectangle", accessibilityDescription: nil) != nil)
        for scheme in [ColorScheme.light, .dark] {
            for width in [CGFloat(900), 1280] {
                window.close()
                window = NSWindow(
                    contentViewController: NSHostingController(
                        rootView: WorkspaceView(workspace: workspace).modelContainer(container)
                            .defaultAppStorage(defaults).preferredColorScheme(scheme)))
                window.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
                window.isReleasedWhenClosed = false
                window.setContentSize(NSSize(width: width, height: 700))
                window.center()
                window.makeKeyAndOrderFront(nil)
                app.activate()
                settle()
                press("Keep computer awake")
                precondition(session.keepAwake && labels().contains { $0.contains("Keeping awake") })
                press("Keep computer awake")
                precondition(!session.keepAwake)
                try snapshot("workspace-\(scheme)-\(Int(width))")
            }
        }
        workspace.requestDisconnectAll()
        precondition(
            workspace.pendingSessionAction == nil && !session.state.active,
            "Idle sessions disconnect without a confirmation")
        print("PASS templates preselect type; terminal tools follow visible surface; idle Disconnect All is immediate")

        workspace.close(session)
        for kind in [RemoteProtocol.rdp, .vnc, .ftp, .ftps] {
            var profile = ConnectionDraft()
            profile.name = "Synthetic toolbar"
            profile.kind = kind
            let desktop = RemoteSession(profile: profile, workspace: workspace, persistent: false)
            desktop.state = .connected
            workspace.sessions = [desktop]
            workspace.selectedSessionID = desktop.id
            settle()
            press("Keep computer awake")
            precondition(desktop.keepAwake && labels().contains { $0.contains("Keeping awake") })
            workspace.close(desktop)
            precondition(!PowerAssertionManager.shared.isActive(sessionID: desktop.id))
        }
        print("PASS Keep Awake toolbar toggles and tab cleanup for RDP, VNC, FTP and FTPS")
        window.setContentSize(NSSize(width: 540, height: 600))
        func showEditor(name: String) {
            var edited = savedDraft
            edited.name = name
            window.contentView = NSHostingView(
                rootView: ConnectionEditor(
                    workspace: workspace, request: EditorRequest(draft: edited, mode: .edit),
                    loadCredential: { _ in nil }
                ).modelContainer(container))
            settle()
        }
        showEditor(name: "Saved without reconnecting")
        precondition(labels().contains("Save") && !labels().contains("Save & Reconnect"))
        let openSession = RemoteSession(profile: savedDraft, workspace: workspace)
        let otherSession = RemoteSession(profile: ConnectionDraft(), workspace: workspace)
        openSession.state = .disconnected
        workspace.sessions = [openSession, otherSession]
        workspace.select(otherSession.id)
        settle()
        precondition(!labels().contains("Save & Reconnect") && labels().contains("Files"))
        press("Files")
        precondition(labels().contains("Compress data during rsync transfers"))
        press("Compress data during rsync transfers")
        precondition(!labels().contains("Save & Reconnect"))
        press("General")
        typeText("Name", "Metadata edit")

        let storageRoot = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("editor-storage")
        let storage = try ConnectionStorage.create(storageRoot, protection: .unencrypted)
        ConnectionStorageSession.use(storage)
        defer {
            ConnectionStorageSession.use(nil)
            try? FileManager.default.removeItem(at: storageRoot)
        }
        press("Save")
        precondition(saved.fileTransfer.compress && openSession.files.settings.compress)
        precondition(saved.name == "Metadata edit", "Save must persist the editor draft: \(labels())")
        precondition(workspace.selectedSession === otherSession && workspace.sessions.first === openSession)

        showEditor(name: "Saved and reconnected")
        typeText("Address", "updated.fixture.invalid")
        press("Save & Reconnect")
        precondition(saved.name == "Saved and reconnected")
        let reconnectDeadline = Date().addingTimeInterval(2)
        while workspace.sessions.first === openSession && Date() < reconnectDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let replacement = workspace.sessions.first!
        precondition(replacement.profile.name == saved.name)
        precondition(workspace.sessions.count == 2 && replacement !== openSession)
        precondition(workspace.selectedSession === replacement && workspace.prompts.first?.sessionID == replacement.id)
        workspace.close(replacement)
        workspace.close(otherSession)
        settle()
        precondition(labels().contains("Save") && !labels().contains("Save & Reconnect"))
        print("PASS editor saves without switching tabs and reconnects a disconnected tab in place")

        let key = ConnectionCredential(
            password: "fixture-passphrase", privateKey: Data("fixture-key".utf8), keyName: "fixture-ed25519")
        saved.authentication = SSHAuthentication.privateKey.rawValue
        saved.port = 2222
        try container.mainContext.save()
        try CredentialStore.save(key, for: saved.id)
        let sshDraft = ConnectionDraft(saved)
        let sshTab = RemoteSession(profile: sshDraft, workspace: workspace)
        sshTab.state = .disconnected
        workspace.sessions = [sshTab]
        workspace.select(sshTab.id)
        window.contentView = NSHostingView(
            rootView: ConnectionEditor(
                workspace: workspace, request: EditorRequest(draft: sshDraft, mode: .edit),
                loadCredential: CredentialStore.load
            ).modelContainer(container))
        settle()
        func protocolPicker(in view: NSView) -> NSSegmentedControl? {
            if let picker = view as? NSSegmentedControl, picker.accessibilityLabel() == "Protocol" { return picker }
            return view.subviews.lazy.compactMap { protocolPicker(in: $0) }.first
        }
        func chooseProtocol(_ kind: RemoteProtocol) {
            let picker = protocolPicker(in: window.contentView!)!
            precondition(picker.isEnabled)
            precondition(
                (0..<picker.segmentCount).map { picker.label(forSegment: $0) } == ["SSH", "RDP", "VNC", "FTP/FTPS"])
            picker.selectedSegment = RemoteProtocol.editorChoices.firstIndex(of: kind.editorChoice)!
            precondition(picker.sendAction(picker.action, to: picker.target))
            settle()
        }
        func displayedPort() -> String {
            let field = nodes(window).first { attribute($0, "accessibilityLabel") as? String == "Port" }!
            return String(describing: attribute(field, "accessibilityValue")!)
        }
        precondition(labels().contains("fixture-ed25519"))
        chooseProtocol(.ftps)
        precondition(displayedPort() == "21" && labels().contains("Password"))
        precondition(labels().contains("Connect via") && !labels().contains("Terminal"))
        precondition(labels().contains { $0.contains("trusted server certificate") })
        typeText("Port", "2121")
        press("Use TLS (FTPS)")
        precondition(displayedPort() == "2121" && labels().contains { $0.contains("plain text") })
        chooseProtocol(.vnc)
        chooseProtocol(.ftp)
        precondition(displayedPort() == "2121" && labels().contains { $0.contains("plain text") })
        press("Use TLS (FTPS)")
        precondition(displayedPort() == "2121" && labels().contains { $0.contains("trusted server certificate") })
        chooseProtocol(.rdp)
        precondition(displayedPort() == "3389" && labels().contains("Save & Reconnect"))
        precondition(labels().contains("Password") && !labels().contains("fixture-ed25519"))
        typeText("Port", "3390")
        chooseProtocol(.ssh)
        precondition(displayedPort() == "2222" && labels().contains("fixture-ed25519"))
        precondition(!labels().contains("Save & Reconnect"))
        let unsavedCredential = try CredentialStore.load(saved.id)
        precondition(saved.kind == .ssh && saved.port == 2222 && unsavedCredential == key)
        chooseProtocol(.rdp)
        precondition(displayedPort() == "3390")
        press("Save & Reconnect")
        let convertedCredential = try CredentialStore.load(saved.id)
        precondition(saved.id == sshDraft.id && saved.kind == .rdp && saved.port == 3390)
        precondition(saved.authentication == SSHAuthentication.password.rawValue && convertedCredential == nil)
        let conversionDeadline = Date().addingTimeInterval(2)
        while workspace.sessions.first === sshTab && Date() < conversionDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        precondition(workspace.sessions.count == 1 && workspace.selectedSession?.profile.kind == .rdp)
        let rdpTab = workspace.sessions.first!
        precondition(rdpTab !== sshTab && workspace.prompts.first?.sessionID == rdpTab.id)
        workspace.close(rdpTab)
        print("PASS saved protocol changes retain editor credentials and reconnect with the final protocol")
    }
}
