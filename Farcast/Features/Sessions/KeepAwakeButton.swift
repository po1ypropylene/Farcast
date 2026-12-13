import IOKit.ps
import SwiftData
import SwiftUI

struct KeepAwakeBadge: View {
    var body: some View {
        Image(systemName: "cup.and.saucer.fill").font(.caption)
            .help("Keeping awake").accessibilityLabel("Keeping awake")
    }
}

extension RemoteSession {
    var keepAwakeBinding: Binding<Bool> {
        Binding(get: { self.keepAwake }, set: { self.setKeepAwake($0) })
    }
}

struct KeepAwakeButton: View {
    @ObservedObject var session: RemoteSession
    @State private var showingOptions = false

    private var hint: LocalizedStringKey {
        if session.state != .connected { return "Connect first" }
        return session.keepAwake
            ? "Keeping computer awake. Click to turn off." : "Keep computer awake while this connection is open"
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                session.setKeepAwake(!session.keepAwake)
            } label: {
                Image(systemName: session.keepAwake ? "cup.and.saucer.fill" : "moon.zzz")
                    .foregroundStyle(session.keepAwake ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(
                        Color.accentColor.opacity(session.keepAwake ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 6)
                    )
                    .contentShape(Rectangle())
            }
            .help(hint).accessibilityLabel("Keep computer awake")
            .accessibilityValue(session.keepAwake ? Text("On") : Text("Off"))
            Button {
                showingOptions.toggle()
            } label: {
                Image(systemName: "chevron.down").font(.caption2).frame(width: 18, height: 24).contentShape(Rectangle())
            }
            .help("Keep awake options").accessibilityLabel("Keep awake options")
            .popover(isPresented: $showingOptions) { KeepAwakePopover(session: session) }
        }
        .buttonStyle(.borderless).controlSize(.regular).disabled(session.state != .connected)
    }
}

private struct KeepAwakePopover: View {
    @ObservedObject var session: RemoteSession
    @State private var saved: SavedConnection?
    @AppStorage("shownKeepAwakeBatteryHint") private var shownBatteryHint = false
    @State private var batteryHint = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Keep computer awake", isOn: session.keepAwakeBinding)
            Toggle(
                "Also keep display on",
                isOn: Binding(
                    get: { session.keepDisplayOn },
                    set: { enabled in
                        session.setKeepDisplayOn(enabled)
                        if saved?.keepAwakeOnConnect == true { saveDefault(true) }
                    }))
            Toggle(
                "Always turn on for this connection",
                isOn: Binding(
                    get: { saved?.keepAwakeOnConnect == true }, set: saveDefault)
            )
            .disabled(saved == nil)
            if batteryHint { Text("Keeping the Mac awake uses more battery.").font(.callout) }
            Text("Only prevents idle sleep. Choosing Sleep or closing the lid can still put your Mac to sleep.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.toggleStyle(.checkbox).padding(14).frame(width: 290)
            .onAppear {
                if session.persistent {
                    let id = session.profile.id
                    saved = try? session.workspace?.modelContext?.fetch(
                        FetchDescriptor<SavedConnection>(predicate: #Predicate { $0.id == id })
                    ).first
                }
                if !shownBatteryHint, let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
                    IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
                {
                    batteryHint = true
                    shownBatteryHint = true
                }
            }
    }

    private func saveDefault(_ enabled: Bool) {
        guard let saved, let context = saved.modelContext else { return }
        let previous = (saved.keepAwakeOnConnect, saved.keepDisplayOn)
        saved.keepAwakeOnConnect = enabled
        saved.keepDisplayOn = enabled && session.keepDisplayOn
        do { try context.save() } catch {
            (saved.keepAwakeOnConnect, saved.keepDisplayOn) = previous
            session.powerError = String(localized: "Couldn’t save keep awake options.")
        }
    }
}

struct KeepAwakeCommands: Commands {
    @FocusedValue(\.powerSession) private var session
    var body: some Commands {
        CommandMenu("Connection") {
            if let session {
                KeepAwakeMenuItem(session: session)
            } else {
                Toggle("Keep Computer Awake", isOn: .constant(false))
                    .keyboardShortcut("k", modifiers: [.option, .command]).disabled(true)
            }
        }
    }
}

private struct KeepAwakeMenuItem: View {
    @ObservedObject var session: RemoteSession
    var body: some View {
        Toggle("Keep Computer Awake", isOn: session.keepAwakeBinding)
            .keyboardShortcut("k", modifiers: [.option, .command]).disabled(session.state != .connected)
    }
}

extension FocusedValues {
    @Entry var powerSession: RemoteSession?
}
