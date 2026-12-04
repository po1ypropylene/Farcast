import AppKit
import Combine
import Darwin
import Foundation
import UniformTypeIdentifiers

enum SSHWorkspaceMode: String, CaseIterable, Identifiable {
    case terminal = "Terminal"
    case files = "Files"
    case split = "Split"
    case tunnels = "Tunnels"
    var id: String { rawValue }
}

struct TransferFile: Identifiable, Equatable {
    let name: String
    let directory: Bool
    let regular: Bool
    let size: UInt64
    var id: String { name }
    var transferable: Bool { directory || regular }
    var sizeLabel: String {
        directory ? "Folder" : ByteCountFormatter.string(fromByteCount: Int64(clamping: size), countStyle: .file)
    }
}

private final class FileWorkCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    func cancel() {
        lock.lock()
        stopped = true
        lock.unlock()
    }
    var cancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }
}

protocol RemoteFileClient: AnyObject {
    var fileOverwritePolicy: String? { get set }
    var onFileConflict: ((String, String) -> Void)? { get set }
    var onFiles: ((String, [AnyHashable: Any], String?) -> Void)? { get set }
    var onFileProgress: ((String, UInt64, UInt64) -> Void)? { get set }
    func resolveFileConflict(_ token: String, overwrite: Bool)
    func cancelFiles()
    func listDirectory(_ path: String, requestID: String)
    func fileOperation(_ kind: String, source: String, destination: String, move: Bool, requestID: String)
}

extension FCSSHClient: RemoteFileClient {}

private struct FileJob: Sendable {
    let id = UUID().uuidString
    let operation: String
    let source: String
    let destination: String
    var move = false
    var local = false
    var preview: URL?
    var cutSource: String?
}

struct FileConflict: Identifiable {
    let id: String
    let name: String
}

private struct FileBuffer {
    let local: Bool
    var sources: [String]
    let cut: Bool
}

/// Listing snapshots are display hints only; native operations always recheck the server.
private struct RemoteFolderCache {
    private struct Entry {
        let files: [TransferFile]
        let fetched: TimeInterval
        let cost: Int
    }
    private var entries: [String: Entry] = [:]
    private var recent: [String] = []
    private var cost = 0
    private let capacity = 4 * 1024 * 1024

    mutating func remove(_ path: String) {
        if let entry = entries.removeValue(forKey: path) { cost -= entry.cost }
        recent.removeAll { $0 == path }
    }
    mutating func files(at path: String, now: TimeInterval) -> [TransferFile]? {
        guard let entry = entries[path] else { return nil }
        guard now - entry.fetched < 30 else {
            remove(path)
            return nil
        }
        recent.removeAll { $0 == path }
        recent.append(path)
        return entry.files
    }
    mutating func store(_ files: [TransferFile], at path: String, now: TimeInterval) {
        remove(path)
        let size = path.utf8.count + files.reduce(0) { $0 + $1.name.utf8.count + 64 }
        guard size <= capacity else { return }
        while cost + size > capacity || recent.count >= 16 {
            remove(recent[0])
        }
        entries[path] = Entry(files: files, fetched: now, cost: size)
        recent.append(path)
        cost += size
    }
}

@MainActor final class SFTPRecentFolders: ObservableObject {
    static let shared = SFTPRecentFolders()
    static let localKey = "sftpRecentLocalFolders"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func paths(for key: String) -> [String] { defaults.stringArray(forKey: key) ?? [] }

    func record(_ path: String, for key: String) {
        let recent = paths(for: key)
        guard recent.first != path else { return }
        objectWillChange.send()
        defaults.set([path] + recent.filter { $0 != path }.prefix(19), forKey: key)
    }
}

/// One controller per file session. Local folders and buffered sources retain their security scopes.
@MainActor final class SFTPController: ObservableObject {
    @Published var settings = FileTransferSettings() {
        didSet {
            if connectedForProbe
                && (oldValue.remoteRsyncPath != settings.remoteRsyncPath
                    || oldValue.method == .sftpOnly && settings.method != .sftpOnly)
            {
                recheck()
            }
        }
    }
    @Published var overwritePolicy = "ask"
    @Published private(set) var localRsync: RsyncDiscovery.Result?
    @Published private(set) var remoteRsync: RsyncDiscovery.Result?
    @Published private(set) var engineBadge: String?
    @Published private(set) var rsyncProgress = ""
    @Published private(set) var fallbackNotice: String?
    private var reportedFallback = false
    private var connectedForProbe = false
    private var probeID: String?
    private var batchSettings = FileTransferSettings()
    private var batchPolicy = "ask"
    private var batchLocal: RsyncInstall?
    private var batchRemote: RsyncInstall?
    private var waitingForProbe = false
    var detecting: Bool {
        connectedForProbe && settings.method != .sftpOnly && (localRsync == nil || remoteRsync == nil)
    }
    var rsyncAvailable: Bool { localRsync?.installs.first != nil && remoteRsync?.installs.first != nil }
    var engineTitle: String {
        if settings.method == .sftpOnly { return "SFTP" }
        if detecting { return "Checking…" }
        return rsyncAvailable ? "rsync" : settings.method == .rsyncOnly ? "rsync unavailable" : "SFTP"
    }
    func connected() {
        guard !connectedForProbe else { return }
        connectedForProbe = true
        recheck(refresh: false)
    }
    func recheck(refresh: Bool = true) {
        guard let client = client as? FCSSHClient, connectedForProbe, settings.method != .sftpOnly else { return }
        let id = UUID().uuidString
        probeID = id
        remoteRsync = nil
        localRsync = nil
        client.probeRsync(settings.remoteRsyncPath ?? "", requestID: id)
        Task {
            let result = await RsyncDiscovery.local(
                override: UserDefaults.standard.string(forKey: RsyncDiscovery.preference) ?? "", refresh: refresh)
            if probeID == id { localRsync = result }
        }
    }
    @Published var remotePath = "."
    @Published var remoteFiles: [TransferFile] = []
    @Published var localURL: URL?
    @Published var localFiles: [TransferFile] = []
    @Published private var working = false
    @Published private var listingID: String?
    var readingFolder: Bool { listingID != nil }
    var busy: Bool { working || readingFolder }
    @Published private(set) var needsLocalAccess = true
    @Published private(set) var cancelling = false
    @Published var message = "Choose Files or Split to browse this server."
    @Published var progress: Double?
    @Published private(set) var transferredBytes: UInt64 = 0
    private var transferStarted: TimeInterval?
    private let clock: () -> TimeInterval
    var transferSpeed: Double? {
        guard let transferStarted, !cancelling else { return nil }
        return Double(transferredBytes) / max(0.001, clock() - transferStarted)
    }
    private func resetTransferSpeed() {
        transferredBytes = 0
        transferStarted = nil
    }
    @Published var error: String?
    @Published private(set) var conflict: FileConflict?
    private var overwriteAll = false
    @Published private(set) var bufferedCount = 0
    var ftpName: String?
    private weak var client: RemoteFileClient?
    private var requestID: String?
    private enum RemoteListing {
        case browse, refresh, reload
    }
    private var remoteListing: RemoteListing?
    private var requestPath = "."
    private var folderCache = RemoteFolderCache()
    @Published private var remoteHistory: [String] = []
    @Published private var historyIndex = -1
    private var requestedHistoryIndex: Int?
    var canGoRemoteBack: Bool { !readingFolder && historyIndex > 0 }
    var canGoRemoteForward: Bool { !readingFolder && historyIndex + 1 < remoteHistory.count }
    private var requested = false
    private var scope: URL?
    private var bufferScope: URL?
    private var buffer: FileBuffer?
    private var jobs: [FileJob] = []
    private var activeJob: FileJob?
    private var preparingTransfers = false
    private var batchFileCounts: [String: Int] = [:]
    private var completedFiles = 0
    private var currentFile: Int?
    private var fileCount = 0
    private var batchCount = 0
    private var completed = 0
    private var localWork = FileWorkCancellation()
    private let homeURL: URL
    private var askedForHome = false
    private var dragToken: String?
    private var draggedSources: [String] = []
    private var draggedLocal = false
    private var dropScopes: [URL] = []
    private var dropProviders: [NSItemProvider] = []
    private var dropAttempt = UUID()
    static let dragType = UTType.utf8PlainText.identifier

    let remoteRecentsKey: String?
    init(
        connectionID: UUID? = nil,
        homeURL: URL? = nil, requiresAccess: Bool = true,
        clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.remoteRecentsKey = connectionID.map { "sftpRecentRemoteFolders." + $0.uuidString }
        self.clock = clock
        let realHome = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        self.homeURL = homeURL ?? URL(fileURLWithPath: realHome, isDirectory: true)
        localURL = self.homeURL
        if !requiresAccess {
            needsLocalAccess = false
            refreshLocal()
        } else if let bookmark = UserDefaults.standard.data(forKey: "sftpHomeAccess") {
            var stale = false
            if let restored = try? URL(
                resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &stale),
                restored.standardizedFileURL == self.homeURL.standardizedFileURL,
                restored.startAccessingSecurityScopedResource()
            {
                scope = restored
                localURL = restored
                needsLocalAccess = false
                if stale { saveHomeAccess(restored) }
                refreshLocal()
            }
        }
    }
    private func saveHomeAccess(_ url: URL) {
        guard url.standardizedFileURL == homeURL.standardizedFileURL,
            let data = try? url.bookmarkData(
                options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        UserDefaults.standard.set(data, forKey: "sftpHomeAccess")
    }
    func prepareLocalAccess() {
        guard needsLocalAccess, !askedForHome else { return }
        askedForHome = true
        chooseLocalFolder()
    }
    func cancel() {
        guard busy, !cancelling else { return }
        cancelling = true
        if !working {
            message = "Cancelling…"
            client?.cancelFiles()
            return
        }
        conflict = nil
        jobs = []
        message = "Cancelling…"
        if activeJob == nil && !dropProviders.isEmpty {
            dropAttempt = UUID()
            releaseDropAccess()
            working = false
            cancelling = false
            message = "Cancelled"
            return
        }
        if activeJob?.local == true { localWork.cancel() } else { client?.cancelFiles() }
    }
    private func releaseDropAccess() {
        for url in dropScopes { url.stopAccessingSecurityScopedResource() }
        dropScopes = []
        dropProviders = []
    }

    func attach(_ client: RemoteFileClient) {
        self.client = client
        (client as? FCSSHClient)?.onRsyncProgress = { [weak self] id, line in
            DispatchQueue.main.async {
                guard let self, self.requestID == id, !self.cancelling else { return }
                if line.hasPrefix("item:") {
                    self.message = String(line.dropFirst(5))
                    return
                }
                let fields = line.split(whereSeparator: { $0.isWhitespace })
                guard fields.count >= 4, let percent = Double(fields[1].dropLast()), (0...100).contains(percent) else {
                    return
                }
                self.progress = percent / 100
                self.rsyncProgress = fields[2] + " · " + fields[3]
            }
        }
        conflict = nil
        overwriteAll = false
        client.onFileConflict = { [weak self, weak client] token, name in
            DispatchQueue.main.async {
                guard let self, let client, self.client === client, self.working, !self.cancelling else {
                    client?.resolveFileConflict(token, overwrite: false)
                    return
                }
                if self.overwriteAll {
                    client.resolveFileConflict(token, overwrite: true)
                } else {
                    self.conflict = FileConflict(id: token, name: name)
                }
            }
        }
        (client as? FCSSHClient)?.onFileTransferItem = { [weak self, weak client] id, current, total in
            DispatchQueue.main.async {
                guard let self, let client, self.client === client else { return }
                self.receiveTransferItem(id: id, current: Int(clamping: current), total: Int(clamping: total))
            }
        }
        preparingTransfers = false
        requested = false
        requestID = nil
        working = false
        progress = nil
        resetTransferSpeed()
        error = nil
        remoteFiles = []
        remotePath = "."
        resetRemoteBrowsing()
        message = "Choose Files or Split to browse this server."
    }
    enum ConflictDecision { case stop, overwriteOnce, overwriteAll }

    func resolveConflict(_ decision: ConflictDecision) {
        guard let conflict else { return }
        self.conflict = nil
        let overwrite = decision != .stop
        if decision == .overwriteAll { overwriteAll = true }
        client?.resolveFileConflict(conflict.id, overwrite: overwrite)
        if !overwrite { cancel() }
    }
    func showFiles() {
        guard !requested, !readingFolder else { return }
        readRemote(path: remotePath, listing: .reload)
    }
    func refreshRemote(path: String? = nil) {
        readRemote(path: path ?? remotePath, listing: .refresh)
    }
    func navigateRemote(path: String) {
        readRemote(path: path)
    }
    func remoteBack() {
        guard canGoRemoteBack else { return }
        readRemote(path: remoteHistory[historyIndex - 1], history: historyIndex - 1)
    }
    func remoteForward() {
        guard canGoRemoteForward else { return }
        readRemote(path: remoteHistory[historyIndex + 1], history: historyIndex + 1)
    }
    private func readRemote(path: String, listing: RemoteListing = .browse, history: Int? = nil) {
        guard !readingFolder, let client else { return }
        requested = true
        requestedHistoryIndex = history
        if listing != .browse { folderCache.remove(path) }
        if let files = folderCache.files(at: path, now: clock()) {
            error = nil
            remotePath = path
            remoteFiles = files
            recordRemoteVisit(path)
            if !working { message = "\(files.count) server items (cached). Refresh to check for changes." }
            return
        }
        remoteListing = listing
        requestPath = path
        let id = UUID().uuidString
        listingID = id
        if !working {
            progress = nil
            message = "Reading server folder…"
            error = nil
        }
        client.listDirectory(requestPath, requestID: id)
    }
    private func recordRemoteVisit(_ path: String) {
        if let remoteRecentsKey { SFTPRecentFolders.shared.record(path, for: remoteRecentsKey) }
        defer { requestedHistoryIndex = nil }
        if let index = requestedHistoryIndex {
            historyIndex = index
            remoteHistory[index] = path
        } else if remoteHistory.indices.contains(historyIndex), remoteHistory[historyIndex] == path {
            return
        } else {
            remoteHistory = Array(remoteHistory.prefix(historyIndex + 1))
            remoteHistory.append(path)
            if remoteHistory.count > 32 { remoteHistory.removeFirst() }
            historyIndex = remoteHistory.count - 1
        }
    }
    private func resetRemoteBrowsing() {
        listingID = nil
        folderCache = RemoteFolderCache()
        remoteHistory = []
        historyIndex = -1
        requestedHistoryIndex = nil
    }
    static func filteredFiles(_ files: [TransferFile], matching query: String) -> [TransferFile] {
        guard !query.isEmpty else { return files }
        return files.filter { $0.name.localizedStandardContains(query) }
    }
    private func begin(_ text: String, id: String = UUID().uuidString) -> String {
        requestID = id
        working = true
        progress = fileCount > 1 && !batchFileCounts.isEmpty ? Double(completedFiles) / Double(fileCount) : nil
        resetTransferSpeed()
        error = nil
        message = text
        return id
    }
    func receive(id: String, result: [AnyHashable: Any], error: String?) {
        if id == probeID {
            remoteRsync = RsyncDiscovery.remote(result["versions"] as? Data, override: settings.remoteRsyncPath)
            return
        }
        if id == listingID {
            listingID = nil
            if cancelling {
                requestedHistoryIndex = nil
                if !working {
                    cancelling = false
                    message = "Cancelled"
                }
                return
            }
            if let error {
                requestedHistoryIndex = nil
                self.error = error
                if !working { message = "Could not open the server folder." }
                return
            }
            remotePath = result["path"] as? String ?? requestPath
            remoteFiles = sorted(
                (result["entries"] as? [[String: Any]] ?? []).compactMap { entry in
                    guard let name = entry["name"] as? String else { return nil }
                    return TransferFile(
                        name: name, directory: entry["directory"] as? Bool ?? false,
                        regular: entry["regular"] as? Bool ?? false,
                        size: (entry["size"] as? NSNumber)?.uint64Value ?? 0)
                })
            if !working { folderCache.store(remoteFiles, at: remotePath, now: clock()) }
            recordRemoteVisit(remotePath)
            if !working {
                message =
                    remoteListing == .refresh
                    ? "Server refreshed · \(remoteFiles.count) items" : "\(remoteFiles.count) server items"
            }
            return
        }
        guard requestID == id else { return }
        if !cancelling, result["startup"] as? Bool == true, let job = activeJob {
            recheck()
            if batchSettings.method == .automatic {
                engineBadge = "SFTP"
                if !reportedFallback {
                    reportedFallback = true
                    fallbackNotice = "rsync unavailable on server, used SFTP"
                }
                client?.fileOperation(
                    job.operation, source: job.source, destination: job.destination, move: job.move, requestID: id)
                return
            }
        }
        engineBadge = nil
        rsyncProgress = ""
        requestID = nil
        resetTransferSpeed()
        if cancelling {
            progress = nil
            preparingTransfers = false
            cancelling = false
            working = false
            activeJob = nil
            jobs = []
            self.error = nil
            message = "Cancelled"
            releaseDropAccess()
            refreshLocal()
            return
        }
        if let error {
            progress = nil
            preparingTransfers = false
            working = false
            self.error = error
            jobs = []
            activeJob = nil
            releaseDropAccess()
            message = "Stopped after \(completed) completed items. Refresh to inspect partial destinations."
            refreshLocal()
            return
        }
        if preparingTransfers {
            preparingTransfers = false
            batchFileCounts = (result["fileCounts"] as? [String: NSNumber] ?? [:]).mapValues { $0.intValue }
            fileCount = batchFileCounts.values.reduce(0, +)
            runNext()
        } else {
            if let preview = activeJob?.preview, !NSWorkspace.shared.open(preview) {
                self.error = "The file was downloaded, but no application could open it."
                working = false
                jobs = []
                releaseDropAccess()
                activeJob = nil
                return
            }
            if let source = activeJob?.cutSource {
                buffer?.sources.removeAll { $0 == source }
                bufferedCount = buffer?.sources.count ?? 0
                if bufferedCount == 0 { clearBuffer() }
            }
            completedFiles += activeJob.map { batchFileCounts[$0.id] ?? 0 } ?? 0
            completed += 1
            activeJob = nil
            runNext()
        }
    }
    private var transferItemLabel: String {
        guard let currentFile else { return "Item \(completed + 1) of \(batchCount)" }
        return "File \(completedFiles + currentFile) of \(fileCount)"
    }
    func receiveTransferItem(id: String, current: Int, total: Int) {
        guard requestID == id, !cancelling else { return }
        currentFile = current
        if batchFileCounts.isEmpty { fileCount = total }
        if fileCount > 1 {
            // A new leaf starts only after the previous file has completed successfully.
            // Use counts rather than bytes so differently sized files have equal weight.
            let finished = completedFiles + max(0, current - 1)
            progress = max(progress ?? 0, min(1, Double(finished) / Double(fileCount)))
        }
        message =
            current == 0 ? (fileCount == 0 ? "Creating folders…" : "Preparing \(fileCount) files…") : transferItemLabel
    }
    func receiveProgress(id: String, bytes: UInt64, total: UInt64) {
        guard requestID == id, !cancelling else { return }
        if bytes == 0 || transferStarted == nil { transferStarted = clock() }
        transferredBytes = bytes
        if fileCount <= 1 {
            progress = total > 0 ? min(1, Double(bytes) / Double(total)) : nil
        }
        message =
            "\(transferItemLabel): \(ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)) transferred"
    }
    func disconnected() {
        connectedForProbe = false
        waitingForProbe = false
        probeID = nil
        localRsync = nil
        remoteRsync = nil
        engineBadge = nil
        fallbackNotice = nil
        reportedFallback = false
        localWork.cancel()
        preparingTransfers = false
        conflict = nil
        overwriteAll = false
        dropAttempt = UUID()
        cancelling = false
        dragToken = nil
        releaseDropAccess()
        client = nil
        requestID = nil
        jobs = []
        activeJob = nil
        working = false
        progress = nil
        resetTransferSpeed()
        requested = false
        remoteFiles = []
        resetRemoteBrowsing()
        clearBuffer()
        message = "Reconnect SSH to browse files."
    }
    func navigateLocal(path: String) {
        guard !path.isEmpty else { return }
        let target: URL
        if path == "~" || path.hasPrefix("~/") {
            target = homeURL.appendingPathComponent(String(path.dropFirst(2)))
        } else {
            target = URL(fileURLWithPath: path, isDirectory: true, relativeTo: localURL ?? homeURL)
        }
        let url = target.standardizedFileURL
        let root = (scope ?? homeURL).resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard !needsLocalAccess, url.resolvingSymlinksInPath().standardizedFileURL.pathComponents.starts(with: root)
        else {
            chooseLocalFolder(startingAt: url)
            return
        }
        refreshLocal(target: url)
    }
    func chooseLocalFolder(startingAt target: URL? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = target ?? localURL ?? homeURL
        panel.message =
            needsLocalAccess
            ? "Allow access to your Home folder for file transfers." : "Choose a local folder for file transfers."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if working, let scope { dropScopes.append(scope) } else { scope?.stopAccessingSecurityScopedResource() }
        scope = url.startAccessingSecurityScopedResource() ? url : nil
        localURL = url
        needsLocalAccess = false
        saveHomeAccess(url)
        refreshLocal()
    }
    func refreshLocal(reportRefresh: Bool = false, target: URL? = nil) {
        guard let localURL = target ?? localURL, !needsLocalAccess else { return }
        do {
            localFiles = sorted(
                try FileManager.default.contentsOfDirectory(
                    at: localURL,
                    includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
                )
                .map { url in
                    let values = try url.resourceValues(forKeys: [
                        .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
                    ])
                    let link = values.isSymbolicLink == true
                    return TransferFile(
                        name: url.lastPathComponent, directory: !link && values.isDirectory == true,
                        regular: !link && values.isRegularFile == true, size: UInt64(max(0, values.fileSize ?? 0)))
                })
            self.localURL = localURL
            if remoteRecentsKey != nil {
                SFTPRecentFolders.shared.record(localURL.path, for: SFTPRecentFolders.localKey)
            }
            if reportRefresh && !working { message = "Local Mac refreshed · \(localFiles.count) items" }
        } catch {
            if target == nil { localFiles = [] }
            self.error = "Could not read the selected local folder. Choose it again to grant access."
        }
    }
    func open(_ file: TransferFile, local: Bool) {
        if file.directory {
            if local { openLocal(file) } else { openRemote(file) }
        } else if !busy, file.regular {
            if local, let url = localURL?.appendingPathComponent(file.name) {
                if !NSWorkspace.shared.open(url) { error = "No application could open this file." }
            } else if !local {
                do {
                    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
                        "Farcast-Previews", isDirectory: true
                    )
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(
                        at: folder, withIntermediateDirectories: true,
                        attributes: [.posixPermissions: 0o700])
                    let url = folder.appendingPathComponent(file.name)
                    run([
                        FileJob(
                            operation: "downloadTree", source: remoteChild(file.name), destination: url.path,
                            preview: url)
                    ])
                } catch { self.error = "Could not create a local preview folder." }
            }
        }
    }
    func reveal(_ files: [TransferFile]) {
        guard let localURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting(files.map { localURL.appendingPathComponent($0.name) })
    }
    func openLocal(_ file: TransferFile) {
        guard file.directory, let localURL else { return }
        self.localURL = localURL.appendingPathComponent(file.name, isDirectory: true)
        refreshLocal()
    }
    func localParent() {
        guard let localURL, canGoLocalUp else { return }
        self.localURL = localURL.deletingLastPathComponent()
        refreshLocal()
    }
    var canGoLocalUp: Bool {
        guard !needsLocalAccess, let localURL else { return false }
        return localURL.standardizedFileURL != (scope ?? homeURL).standardizedFileURL
    }
    func openRemote(_ file: TransferFile) {
        guard file.directory else { return }
        navigateRemote(path: remoteChild(file.name))
    }
    func remoteParent() {
        navigateRemote(
            path: (remotePath as NSString).deletingLastPathComponent.isEmpty
                ? "/" : (remotePath as NSString).deletingLastPathComponent)
    }
    private func remoteChild(_ name: String) -> String { Self.child(name, root: remotePath) }
    private static func child(_ name: String, root: String) -> String { root == "/" ? "/\(name)" : "\(root)/\(name)" }
    private func paths(_ files: [TransferFile], local: Bool) -> [String] {
        if local { return files.compactMap { localURL?.appendingPathComponent($0.name).path } }
        return files.map { remoteChild($0.name) }
    }
    func transfer(_ files: [TransferFile], upload: Bool) {
        guard !busy, !needsLocalAccess, let localURL, !files.isEmpty, files.allSatisfy(\.transferable) else { return }
        run(
            files.map { file in
                FileJob(
                    operation: upload ? "uploadTree" : "downloadTree",
                    source: upload ? localURL.appendingPathComponent(file.name).path : remoteChild(file.name),
                    destination: upload ? remoteChild(file.name) : localURL.appendingPathComponent(file.name).path)
            })
    }
    func copy(_ files: [TransferFile], local: Bool, cut: Bool) {
        guard !busy, !files.isEmpty, files.allSatisfy(\.transferable) else { return }
        clearBuffer()
        if local, let scope, scope.startAccessingSecurityScopedResource() { bufferScope = scope }
        buffer = FileBuffer(local: local, sources: paths(files, local: local), cut: cut)
        bufferedCount = buffer?.sources.count ?? 0
        message = "\(bufferedCount) items \(cut ? "cut" : "copied"). Choose a destination folder and Paste."
    }
    private func clearBuffer() {
        bufferScope?.stopAccessingSecurityScopedResource()
        bufferScope = nil
        buffer = nil
        bufferedCount = 0
    }
    func canPaste(local: Bool) -> Bool {
        !busy && bufferedCount > 0 && (!local || (localURL != nil && !needsLocalAccess))
            && (local && buffer?.local == true || client != nil)
    }
    var pasteMovesItems: Bool { buffer?.cut == true }
    func paste(local: Bool) {
        guard canPaste(local: local), let buffer else { return }
        let destinationRoot = local ? localURL!.path : remotePath
        run(
            buffer.sources.map { source in
                let destination = Self.child((source as NSString).lastPathComponent, root: destinationRoot)
                if buffer.local && local {
                    return FileJob(
                        operation: buffer.cut ? "move" : "copy", source: source, destination: destination,
                        local: true, cutSource: buffer.cut ? source : nil)
                }
                if !buffer.local && !local {
                    return FileJob(
                        operation: buffer.cut ? "rename" : "copyRemote", source: source, destination: destination,
                        cutSource: buffer.cut ? source : nil)
                }
                return FileJob(
                    operation: buffer.local ? "uploadTree" : "downloadTree", source: source, destination: destination,
                    move: buffer.cut, cutSource: buffer.cut ? source : nil)
            })
    }
    func copyPaths(_ files: [TransferFile], local: Bool) {
        let value = paths(files, local: local).joined(separator: "\n")
        guard !value.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        message = "Copied \(files.count) paths"
    }
    func rename(_ file: TransferFile, local: Bool, name: String) {
        guard validName(name), let source = paths([file], local: local).first else { return }
        let root = local ? localURL!.path : remotePath
        run([
            FileJob(
                operation: local ? "move" : "rename", source: source, destination: Self.child(name, root: root),
                local: local)
        ])
    }
    func newFolder(local: Bool, name: String) {
        guard validName(name), let root = local ? localURL?.path : remotePath else { return }
        run([
            FileJob(
                operation: "mkdir", source: Self.child(name, root: root), destination: "",
                local: local)
        ])
    }
    func delete(_ files: [TransferFile], local: Bool) {
        run(
            paths(files, local: local).map {
                FileJob(operation: local ? "trash" : "removeTree", source: $0, destination: "", local: local)
            })
    }
    private func validName(_ name: String) -> Bool {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
            error = "Enter a single file or folder name without slashes."
            return false
        }
        return true
    }
    private func run(_ work: [FileJob]) {
        guard !working, !work.isEmpty, work.allSatisfy({ $0.local || client != nil }) else { return }
        if work.contains(where: { !$0.local && ($0.operation != "downloadTree" || $0.move) }) {
            // Recursive writes/moves may affect several cached ancestors, even on failure.
            folderCache = RemoteFolderCache()
        }
        if settings.method != .sftpOnly, let issue = settings.validationMessage {
            error = issue
            return
        }
        batchSettings = settings
        batchPolicy = overwritePolicy
        client?.fileOverwritePolicy = batchPolicy
        fallbackNotice = nil
        if work.contains(where: { $0.move }) && batchPolicy == "skip" {
            error = "Choose Ask or Overwrite before moving items so every source is copied before removal."
            return
        }
        localWork = FileWorkCancellation()
        overwriteAll = false
        conflict = nil
        jobs = work
        batchCount = work.count
        completed = 0
        completedFiles = 0
        batchFileCounts = [:]
        fileCount = 0
        let copies = work.allSatisfy { !$0.local && !$0.move && ["uploadTree", "downloadTree"].contains($0.operation) }
        if copies && batchSettings.method != .sftpOnly && detecting {
            let id = begin("Checking rsync…")
            waitingForProbe = true
            Task {
                for _ in 0..<30 where detecting && requestID == id && !cancelling {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                guard waitingForProbe, requestID == id else { return }
                waitingForProbe = false
                if cancelling {
                    receive(id: id, result: [:], error: nil)
                    return
                }
                startBatch(work, copies: copies)
            }
        } else {
            startBatch(work, copies: copies)
        }
    }
    private func startBatch(_ work: [FileJob], copies: Bool) {
        batchLocal = copies && batchSettings.method != .sftpOnly ? localRsync?.installs.first : nil
        batchRemote = copies && batchSettings.method != .sftpOnly ? remoteRsync?.installs.first : nil
        if batchSettings.method == .rsyncOnly
            && work.contains(where: { ["uploadTree", "downloadTree"].contains($0.operation) })
            && (batchLocal == nil || batchRemote == nil)
        {
            let id = begin("Checking rsync…")
            receive(
                id: id, result: [:],
                error: copies
                    ? "rsync is unavailable on this Mac or server."
                    : "Move uses SFTP to verify the source before removing it.")
            return
        }
        if batchLocal != nil && batchRemote != nil {
            preparingTransfers = false
            runNext()
            return
        }
        preparingTransfers =
            client is FCSSHClient
            && work.allSatisfy {
                !$0.local && ["uploadTree", "downloadTree", "copyRemote"].contains($0.operation)
            }
        if preparingTransfers {
            let id = begin("Counting files…")
            (client as? FCSSHClient)?.prepareFileTransfers(
                work.map { ["id": $0.id, "kind": $0.operation, "path": $0.source] }, requestID: id)
        } else {
            runNext()
        }
    }
    private func runNext() {
        guard !jobs.isEmpty else {
            progress = fileCount > 0 ? 1 : nil
            working = false
            releaseDropAccess()
            message = "Completed \(completed) items"
            refreshLocal()
            if client != nil { readRemote(path: remotePath, listing: .reload) }
            return
        }
        let job = jobs.removeFirst()
        activeJob = job
        currentFile = nil
        if batchFileCounts.isEmpty { fileCount = 0 }
        let action = job.operation == "removeTree" ? "Deleting" : "Preparing"
        let id = begin(
            "\(action) item \(completed + 1) of \(batchCount): \((job.source as NSString).lastPathComponent)",
            id: job.id)
        if job.local {
            let cancellation = localWork
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                let failure = Self.performLocal(job, cancellation: cancellation)
                DispatchQueue.main.async { self.receive(id: id, result: [:], error: failure) }
            }
        } else if let binary = batchLocal, let server = batchRemote {
            let upload = job.operation == "uploadTree"
            engineBadge = batchSettings.compress ? "rsync · compressed" : "rsync"
            (client as? FCSSHClient)?.transferRsync(
                [
                    "binary": binary.path, "server": server.path, "local": upload ? job.source : job.destination,
                    "remote": upload ? job.destination : job.source, "upload": upload, "policy": batchPolicy,
                    "compress": batchSettings.compress, "extra": batchSettings.extraRsyncArgs,
                ], requestID: id)
        } else {
            engineBadge = ["uploadTree", "downloadTree"].contains(job.operation) ? (ftpName ?? "SFTP") : nil
            client?.fileOperation(
                job.operation, source: job.source, destination: job.destination, move: job.move, requestID: id)
        }
    }
    nonisolated private static func performLocal(_ job: FileJob, cancellation: FileWorkCancellation) -> String? {
        let manager = FileManager.default
        let source = URL(fileURLWithPath: job.source)
        let destination = URL(fileURLWithPath: job.destination)
        do {
            guard !cancellation.cancelled else { return "Operation cancelled." }
            if job.operation == "copy" || job.operation == "move" {
                let src = source.resolvingSymlinksInPath().path
                let dst = destination.resolvingSymlinksInPath().path
                guard src != dst, !dst.hasPrefix(src + "/"), !manager.fileExists(atPath: job.destination) else {
                    return "Choose a destination outside the source folder with no existing item of the same name."
                }
                if job.operation == "move" && renamex_np(job.source, job.destination, UInt32(RENAME_EXCL)) == 0 {
                    return nil
                }
                if job.operation == "move" && errno != EXDEV { throw CocoaError(.fileWriteUnknown) }
                try copyLocalTree(
                    source, destination: destination, move: job.operation == "move", cancellation: cancellation)
            } else if job.operation == "mkdir" {
                guard !manager.fileExists(atPath: job.source) else { throw CocoaError(.fileWriteFileExists) }
                try manager.createDirectory(
                    at: source, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            } else if job.operation == "trash" {
                try manager.trashItem(at: source, resultingItemURL: nil)
            }
            return nil
        } catch {
            return "The local operation failed. Check access and destination names; existing items are never replaced."
        }
    }
    nonisolated private static func fingerprint(_ path: String) throws -> String {
        var info = stat()
        guard lstat(path, &info) == 0 else { throw CocoaError(.fileReadUnknown) }
        let type = info.st_mode & S_IFMT
        guard type == S_IFREG || type == S_IFDIR else { throw CocoaError(.fileReadUnsupportedScheme) }
        return fingerprint(info)
    }
    nonisolated private static func fingerprint(_ info: stat) -> String {
        "\(info.st_dev):\(info.st_ino):\(info.st_size):\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec):\(info.st_mode & S_IFMT)"
    }
    nonisolated private static func copyLocalTree(
        _ source: URL, destination: URL, move: Bool, cancellation: FileWorkCancellation
    ) throws {
        let manager = FileManager.default
        var entries = [source]
        var scanError: Error?
        let rootValues = try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        if rootValues.isDirectory == true && rootValues.isSymbolicLink != true {
            guard
                let items = manager.enumerator(
                    at: source, includingPropertiesForKeys: [.isSymbolicLinkKey],
                    errorHandler: { _, error in
                        scanError = error
                        return false
                    })
            else { throw CocoaError(.fileReadUnknown) }
            for case let url as URL in items {
                guard !cancellation.cancelled, entries.count < 20000, items.level <= 64 else {
                    throw CocoaError(.userCancelled)
                }
                _ = try fingerprint(url.path)
                entries.append(url)
            }
        }
        if let scanError { throw scanError }
        let snapshots = try entries.map { try fingerprint($0.path) }
        for (index, url) in entries.enumerated() {
            guard !cancellation.cancelled, try fingerprint(url.path) == snapshots[index] else {
                throw CocoaError(.userCancelled)
            }
            let relative = url.path == source.path ? "" : String(url.path.dropFirst(source.path.count + 1))
            let target = relative.isEmpty ? destination : destination.appendingPathComponent(relative)
            var info = stat()
            guard lstat(url.path, &info) == 0 else { throw CocoaError(.fileReadUnknown) }
            if info.st_mode & S_IFMT == S_IFDIR {
                guard mkdir(target.path, 0o700) == 0 else { throw CocoaError(.fileWriteFileExists) }
            } else {
                try copyLocalFile(
                    url.path, destination: target.path, expected: snapshots[index], cancellation: cancellation)
            }
        }
        if move {
            guard try entries.map({ try fingerprint($0.path) }) == snapshots else { throw CocoaError(.fileReadUnknown) }
            for (index, url) in entries.enumerated().reversed() {
                guard !cancellation.cancelled else { throw CocoaError(.userCancelled) }
                var info = stat()
                guard lstat(url.path, &info) == 0 else { throw CocoaError(.fileReadUnknown) }
                let current = try fingerprint(url.path)
                if info.st_mode & S_IFMT == S_IFDIR {
                    guard current.split(separator: ":").prefix(2) == snapshots[index].split(separator: ":").prefix(2)
                    else {
                        throw CocoaError(.fileReadUnknown)
                    }
                } else {
                    guard current == snapshots[index] else { throw CocoaError(.fileReadUnknown) }
                }
                let rc = info.st_mode & S_IFMT == S_IFDIR ? rmdir(url.path) : unlink(url.path)
                guard rc == 0 else { throw CocoaError(.fileWriteUnknown) }
            }
        }
    }
    nonisolated private static func copyLocalFile(
        _ source: String, destination: String, expected: String, cancellation: FileWorkCancellation
    ) throws {
        let staging =
            (destination as NSString).deletingLastPathComponent + "/.farcast-transfer-" + UUID().uuidString
        let input = Darwin.open(source, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard input >= 0 else { throw CocoaError(.fileReadUnknown) }
        defer { close(input) }
        let output = Darwin.open(staging, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard output >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer {
            close(output)
            unlink(staging)
        }
        var initial = stat()
        guard fstat(input, &initial) == 0, initial.st_mode & S_IFMT == S_IFREG, fingerprint(initial) == expected else {
            throw CocoaError(.fileReadUnknown)
        }
        var bytes = 0
        var buffer = [UInt8](repeating: 0, count: 32768)
        while !cancellation.cancelled {
            let count = buffer.withUnsafeMutableBytes { Darwin.read(input, $0.baseAddress, $0.count) }
            guard count >= 0 else { throw CocoaError(.fileReadUnknown) }
            if count == 0 { break }
            var offset = 0
            while offset < count && !cancellation.cancelled {
                let written = buffer.withUnsafeBytes {
                    Darwin.write(output, $0.baseAddress!.advanced(by: offset), count - offset)
                }
                guard written > 0 else { throw CocoaError(.fileWriteUnknown) }
                offset += written
            }
            bytes += offset
        }
        var final = stat()
        guard !cancellation.cancelled, bytes == initial.st_size, fstat(input, &final) == 0,
            fingerprint(final) == expected, try fingerprint(source) == expected,
            fsync(output) == 0, link(staging, destination) == 0
        else { throw CocoaError(.fileWriteUnknown) }
    }
    func dragProvider(_ files: [TransferFile], local: Bool) -> NSItemProvider {
        let provider = NSItemProvider()
        guard !busy, !files.isEmpty, files.allSatisfy(\.transferable) else { return provider }
        let sources = paths(files, local: local)
        let token =
            draggedSources == sources && draggedLocal == local ? (dragToken ?? UUID().uuidString) : UUID().uuidString
        dragToken = token
        draggedSources = sources
        draggedLocal = local
        return NSItemProvider(object: token as NSString)
    }
    func acceptDrop(_ providers: [NSItemProvider], local: Bool, folder: String? = nil) -> Bool {
        guard !busy, !providers.isEmpty, !local || !needsLocalAccess, local || client != nil else { return false }
        let root = local ? localURL!.path : remotePath
        let destinationRoot = folder.map { Self.child($0, root: root) } ?? root
        if let internalProvider = providers.first(where: {
            !$0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                && $0.hasItemConformingToTypeIdentifier(Self.dragType)
        }) {
            internalProvider.loadDataRepresentation(forTypeIdentifier: Self.dragType) { [weak self] data, _ in
                DispatchQueue.main.async {
                    guard let self, !self.busy, let data, let token = String(data: data, encoding: .utf8),
                        let currentToken = self.dragToken, token == currentToken
                    else {
                        return
                    }
                    let sourceLocal = self.draggedLocal
                    let work = self.draggedSources.map { source in
                        FileJob(
                            operation: sourceLocal && local
                                ? "copy" : sourceLocal ? "uploadTree" : local ? "downloadTree" : "copyRemote",
                            source: source,
                            destination: Self.child((source as NSString).lastPathComponent, root: destinationRoot),
                            local: sourceLocal && local)
                    }
                    self.dragToken = nil
                    self.run(work)
                }
            }
            return true
        }
        let external = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !external.isEmpty else { return false }
        working = true
        message = "Preparing dropped files…"
        dropProviders = external
        dropAttempt = UUID()
        let attempt = dropAttempt
        Task { [weak self] in
            guard let self else { return }
            var sources: [URL] = []
            for provider in external {
                let url: URL? = await withCheckedContinuation { continuation in
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        continuation.resume(returning: url)
                    }
                }
                if let url, url.isFileURL { sources.append(url) }
            }
            guard self.dropAttempt == attempt else { return }
            guard self.busy, self.dropProviders.count == external.count, !self.cancelling else {
                self.releaseDropAccess()
                self.working = false
                self.cancelling = false
                return
            }
            for url in sources where url.startAccessingSecurityScopedResource() { self.dropScopes.append(url) }
            self.working = false
            guard sources.count == external.count else {
                self.releaseDropAccess()
                self.error = "Some dropped items could not be opened. Drop files or folders from Finder."
                return
            }
            self.run(
                sources.map {
                    FileJob(
                        operation: local ? "copy" : "uploadTree", source: $0.path,
                        destination: Self.child($0.lastPathComponent, root: destinationRoot), local: local)
                })
        }
        return true
    }
    private func sorted(_ files: [TransferFile]) -> [TransferFile] {
        files.sorted {
            if $0.directory != $1.directory { return $0.directory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
    deinit {
        scope?.stopAccessingSecurityScopedResource()
        bufferScope?.stopAccessingSecurityScopedResource()
        for url in dropScopes { url.stopAccessingSecurityScopedResource() }
    }
}
