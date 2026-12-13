import Foundation
import SwiftData

@Model final class SavedConnection {
    @Attribute(.unique) var id: UUID
    var name: String
    var host: String
    var port: Int
    var protocolName: String
    var username: String
    var domain: String
    var authentication: String
    var folderID: UUID?
    // Retained for compatibility with existing libraries; favourites are no longer exposed.
    var favoriteOrder: Int? = nil
    var favorite: Bool
    var notes: String
    var fontSize: Double
    var terminalTheme: String
    var desktopWidth: Int
    var desktopHeight: Int
    var rdpDisplayMode: String? = nil
    var dynamicResolution: Bool
    var vncRemoteIsMac: Bool? = nil
    var rdpLaunchFullScreen: Bool? = nil
    var rdpUseAllMonitors: Bool? = nil
    var rdpRetinaDisplay: Bool? = nil
    var clipboard: Bool
    var rdpFolderExports: Data? = nil
    var wireGuardID: UUID? = nil
    var keepAwakeOnConnect: Bool? = nil
    var keepDisplayOn: Bool? = nil
    var audioPlayback: Bool = true
    var sshFileTransfer: Data? = nil
    var fileTransfer: FileTransferSettings {
        get {
            sshFileTransfer.flatMap { try? JSONDecoder().decode(FileTransferSettings.self, from: $0) }
                ?? FileTransferSettings()
        }
        set { sshFileTransfer = try? JSONEncoder().encode(newValue) }
    }
    var sshForwardingRules: Data? = nil
    var lastConnected: Date?
    var created: Date
    init(draft: ConnectionDraft) {
        id = draft.id
        name = draft.name
        host = draft.host
        port = draft.port
        protocolName = draft.kind.rawValue
        username = draft.username
        domain = draft.domain
        authentication = draft.authentication.rawValue
        folderID = draft.folderID
        favorite = draft.favorite
        notes = draft.notes
        fontSize = draft.fontSize
        terminalTheme = draft.terminalTheme
        desktopWidth = draft.desktopWidth
        desktopHeight = draft.desktopHeight
        rdpDisplayMode = draft.displayMode.rawValue
        dynamicResolution = draft.dynamicResolution
        vncRemoteIsMac = draft.vncRemoteIsMac
        rdpLaunchFullScreen = draft.launchFullScreen
        rdpUseAllMonitors = draft.useAllMonitors
        rdpRetinaDisplay = draft.retinaDisplay
        clipboard = draft.clipboard
        rdpFolderExports = try? JSONEncoder().encode(draft.redirectedFolders)
        wireGuardID = draft.wireGuardID
        keepAwakeOnConnect = draft.keepAwakeOnConnect
        keepDisplayOn = draft.keepDisplayOn
        audioPlayback = draft.audioPlayback
        sshFileTransfer = try? JSONEncoder().encode(draft.fileTransfer)
        sshForwardingRules = try? JSONEncoder().encode(draft.forwardingRules)
        created = Date()
    }
    func duplicate() -> SavedConnection {
        var draft = ConnectionDraft(self)
        draft.id = UUID()
        draft.name += " Copy"
        let copy = SavedConnection(draft: draft)
        // Retain optional/raw metadata exactly, including settings from newer versions.
        copy.protocolName = protocolName
        copy.authentication = authentication
        copy.vncRemoteIsMac = vncRemoteIsMac
        copy.rdpDisplayMode = rdpDisplayMode
        copy.rdpLaunchFullScreen = rdpLaunchFullScreen
        copy.rdpUseAllMonitors = rdpUseAllMonitors
        copy.rdpRetinaDisplay = rdpRetinaDisplay
        copy.rdpFolderExports = rdpFolderExports
        copy.sshFileTransfer = sshFileTransfer
        copy.sshForwardingRules = sshForwardingRules
        return copy
    }
    var kind: RemoteProtocol { RemoteProtocol(rawValue: protocolName) ?? .ssh }
    func update(from draft: ConnectionDraft) {
        name = draft.name
        host = draft.host
        port = draft.port
        protocolName = draft.kind.rawValue
        username = draft.username
        domain = draft.domain
        authentication = draft.authentication.rawValue
        folderID = draft.folderID
        favorite = draft.favorite
        notes = draft.notes
        fontSize = draft.fontSize
        terminalTheme = draft.terminalTheme
        desktopWidth = draft.desktopWidth
        desktopHeight = draft.desktopHeight
        rdpDisplayMode = draft.displayMode.rawValue
        dynamicResolution = draft.dynamicResolution
        vncRemoteIsMac = draft.vncRemoteIsMac
        rdpLaunchFullScreen = draft.launchFullScreen
        rdpUseAllMonitors = draft.useAllMonitors
        rdpRetinaDisplay = draft.retinaDisplay
        clipboard = draft.clipboard
        rdpFolderExports = try? JSONEncoder().encode(draft.redirectedFolders)
        wireGuardID = draft.wireGuardID
        keepAwakeOnConnect = draft.keepAwakeOnConnect
        keepDisplayOn = draft.keepDisplayOn
        audioPlayback = draft.audioPlayback
        sshFileTransfer = try? JSONEncoder().encode(draft.fileTransfer)
        sshForwardingRules = try? JSONEncoder().encode(draft.forwardingRules)
    }
}
