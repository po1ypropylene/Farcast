import AppKit
import Combine
import Sparkle
import SwiftUI

@MainActor final class SoftwareUpdates: NSObject, ObservableObject, SPUUpdaterDelegate {
    private weak var workspace: Workspace?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
    @Published private(set) var canCheck = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var automaticChecks = false
    @Published private(set) var automaticDownloads = false
    @Published private(set) var waitingToRestart = false

    func start(workspace: Workspace) {
        guard self.workspace == nil else { return }
        self.workspace = workspace
        controller.startUpdater()
        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        updater.publisher(for: \.lastUpdateCheckDate).assign(to: &$lastCheck)
        updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automaticChecks)
        updater.publisher(for: \.automaticallyDownloadsUpdates).assign(to: &$automaticDownloads)
    }

    func check() { controller.checkForUpdates(nil) }
    func setChecks(_ enabled: Bool) { controller.updater.automaticallyChecksForUpdates = enabled }
    func setDownloads(_ enabled: Bool) { controller.updater.automaticallyDownloadsUpdates = enabled }

    private var busy: Bool {
        workspace?.sessions.contains { $0.state.active || $0.files.busy || $0.forwarding.hasActiveTunnels } == true
    }

    @objc(updater:shouldPostponeRelaunchForUpdate:untilInvokingBlock:)
    func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock install: @escaping () -> Void
    ) -> Bool {
        guard busy else { return false }
        waitingToRestart = true
        let alert = NSAlert()
        alert.messageText = "Farcast will restart when your sessions finish"
        alert.informativeText = "Finish file transfers and disconnect active sessions to install the update."
        alert.runModal()
        Task {
            while busy {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            waitingToRestart = false
            install()
        }
        return true
    }
}

struct UpdateSettings: View {
    @ObservedObject var updates: SoftwareUpdates

    var body: some View {
        FormSection(title: "Software Update") {
            SettingsRow(label: "") {
                Toggle(
                    "Check for updates daily", isOn: Binding(get: { updates.automaticChecks }, set: updates.setChecks))
            }
            SettingsRow(label: "") {
                Toggle(
                    "Automatically download updates",
                    isOn: Binding(get: { updates.automaticDownloads }, set: updates.setDownloads)
                )
                .disabled(!updates.automaticChecks)
            }
            SettingsRow(
                label: "Last checked",
                caption: updates.waitingToRestart ? "Restart pending until sessions and transfers finish." : ""
            ) {
                Text(updates.lastCheck?.formatted(date: .abbreviated, time: .shortened) ?? "Never")
                Button("Check Now") { updates.check() }.disabled(!updates.canCheck)
            }
        }
    }
}
