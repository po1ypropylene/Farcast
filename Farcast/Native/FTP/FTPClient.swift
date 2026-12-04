import Foundation

private struct FTPError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private struct FTPEntry {
    let name: String
    let type: FileAttributeType
    let size: UInt64

    var dictionary: [String: Any] {
        ["name": name, "directory": type == .typeDirectory, "regular": type == .typeRegular, "size": size]
    }

    static func parse(_ data: Data, machine: Bool) throws -> [FTPEntry] {
        guard let text = String(data: data, encoding: .utf8) else {
            throw FTPError("Expected a UTF-8 directory listing.")
        }
        let invalid = FTPError("Unsupported FTP directory listing.")
        var names = Set<String>()
        return try text.split(whereSeparator: \.isNewline).compactMap { line in
            let name: String
            let type: FileAttributeType
            let size: UInt64
            if machine {
                guard let space = line.firstIndex(of: " ") else { throw invalid }
                var facts = [String: String]()
                for fact in line[..<space].lowercased().split(separator: ";") {
                    let pair = fact.split(separator: "=", maxSplits: 1)
                    if pair.count == 2 { facts[String(pair[0])] = String(pair[1]) }
                }
                guard let kind = facts["type"] else { throw invalid }
                if kind == "cdir" || kind == "pdir" { return nil }
                type = kind == "dir" ? .typeDirectory : kind == "file" ? .typeRegular : .typeUnknown
                size = UInt64(facts["size"] ?? "") ?? 0
                name = String(line[line.index(after: space)...])
            } else {
                if line.hasPrefix("total ") { return nil }
                let fields = line.split(maxSplits: 8, whereSeparator: \.isWhitespace)
                guard fields.count == 9, let bytes = UInt64(fields[4]) else { throw invalid }
                type = line.first == "d" ? .typeDirectory : line.first == "-" ? .typeRegular : .typeUnknown
                size = bytes
                name = String(fields[8])
            }
            if name == "." || name == ".." { return nil }
            guard !name.isEmpty, !name.contains("/"), !name.containsControl, names.insert(name).inserted else {
                throw invalid
            }
            return FTPEntry(name: name, type: type, size: size)
        }
    }
}

extension String {
    fileprivate var containsControl: Bool { rangeOfCharacter(from: .controlCharacters) != nil }
    fileprivate var parentFolder: String { (self as NSString).deletingLastPathComponent }
    fileprivate var leaf: String { (self as NSString).lastPathComponent }
    fileprivate func child(_ name: String) -> String { self == "/" ? "/" + name : self + "/" + name }
}

// The queue owns all transport and filesystem operations. The condition lets Stop
// interrupt both libcurl progress callbacks and a pending overwrite decision.
final class FTPClient: RemoteFileClient, @unchecked Sendable {
    private let queue = DispatchQueue(label: "Farcast.FTP", qos: .userInitiated)
    private let transport: FCFTPTransport
    private let condition = NSCondition()
    private var generation = 0
    private var activeGeneration = 0
    private var conflict: String?
    private var overwrite = false
    private var machineListing = true
    private let files = FileManager.default
    private var currentID = ""
    private var lastProgress = 0.0
    private var policy = "ask"
    var fileOverwritePolicy: String?
    var onFileConflict: ((String, String) -> Void)?
    var onFiles: ((String, [AnyHashable: Any], String?) -> Void)?
    var onFileProgress: ((String, UInt64, UInt64) -> Void)?
    var onConnect: ((String?, Bool) -> Void)?

    init(transport: FCFTPTransport) {
        self.transport = transport
        transport.progress = { [weak self] bytes, total in
            guard let self, !cancelled else { return false }
            let now = ProcessInfo.processInfo.systemUptime
            if total > 0 && (now - lastProgress >= 0.1 || bytes == total && now - lastProgress >= 0.02) {
                lastProgress = now
                onFileProgress?(currentID, bytes, total)
            }
            return true
        }
    }

    private var cancelled: Bool {
        condition.lock()
        defer { condition.unlock() }
        return generation != activeGeneration
    }

    func cancelFiles() {
        condition.lock()
        generation += 1
        conflict = nil
        overwrite = false
        condition.broadcast()
        condition.unlock()
    }

    func resolveFileConflict(_ token: String, overwrite: Bool) {
        condition.lock()
        defer { condition.unlock() }
        guard conflict == token else { return }
        self.overwrite = overwrite
        conflict = nil
        condition.broadcast()
    }

    private func replace(_ name: String) throws -> Bool {
        if policy == "skip" { return false }
        if policy == "overwrite" { return true }
        let token = UUID().uuidString
        condition.lock()
        guard generation == activeGeneration else {
            condition.unlock()
            throw CancellationError()
        }
        conflict = token
        condition.unlock()
        onFileConflict?(token, name)
        condition.lock()
        defer { condition.unlock() }
        while conflict != nil { condition.wait() }
        guard overwrite && generation == activeGeneration else { throw CancellationError() }
        return true
    }

    private func enqueue(_ id: String, work: @escaping @Sendable () throws -> [AnyHashable: Any]) {
        condition.lock()
        let attempt = generation
        condition.unlock()
        let selectedPolicy = fileOverwritePolicy ?? "ask"
        queue.async { [self] in
            activeGeneration = attempt
            currentID = id
            policy = selectedPolicy
            do {
                try check()
                let result = try work()
                if id.isEmpty { onConnect?(nil, false) } else { onFiles?(id, result, nil) }
            } catch {
                if id.isEmpty {
                    onConnect?(error.localizedDescription, transport.response == 530)
                } else {
                    onFiles?(id, [:], error.localizedDescription)
                }
            }
        }
    }

    private func check() throws {
        if cancelled { throw CancellationError() }
    }

    func connect() {
        enqueue("") { [self] in
            try command([])
            return [:]
        }
    }

    private func command(_ commands: [String]) throws {
        try check()
        guard !commands.contains(where: \.containsControl) else { throw FTPError("Invalid FTP path.") }
        _ = try transport.perform("", listing: nil, commands: commands, upload: nil, download: nil)
    }

    func listDirectory(_ path: String, requestID: String) {
        enqueue(requestID) { [self] in
            let home = transport.home ?? "/"
            let absolute = path.hasPrefix("/") ? path : home.child(path)
            var parts = [String]()
            for part in absolute.split(separator: "/") {
                if part == ".." {
                    if !parts.isEmpty { parts.removeLast() }
                } else if part != "." {
                    parts.append(String(part))
                }
            }
            let folder = "/" + parts.joined(separator: "/")
            return ["path": folder, "entries": try entries(folder).map(\.dictionary)]
        }
    }

    private func entries(_ folder: String) throws -> [FTPEntry] {
        try check()
        guard folder.hasPrefix("/"), !folder.containsControl else { throw FTPError("Invalid FTP folder.") }
        let path = folder.child("")
        let data: Data
        do {
            data = try transport.perform(
                path, listing: machineListing ? "MLSD" : "LIST", commands: [], upload: nil, download: nil)
        } catch {
            guard machineListing, [500, 501, 502, 504].contains(transport.response) else { throw error }
            machineListing = false
            return try entries(folder)
        }
        return try FTPEntry.parse(data, machine: machineListing)
    }

    private func remoteType(_ path: String) throws -> FileAttributeType? {
        try entries(path.parentFolder).first { $0.name == path.leaf }?.type
    }

    private func localType(_ path: String) throws -> FileAttributeType? {
        do {
            return try files.attributesOfItem(atPath: path)[.type] as? FileAttributeType
        } catch CocoaError.fileReadNoSuchFile, CocoaError.fileNoSuchFile {
            return nil
        }
    }

    func fileOperation(_ kind: String, source: String, destination: String, move: Bool, requestID: String) {
        enqueue(requestID) { [self] in
            guard !move else {
                throw FTPError("Copy across FTP first, then delete the original after checking the copy.")
            }
            switch kind {
            case "mkdir": try command(["MKD " + source])
            case "rename":
                guard try remoteType(destination) == nil else { throw FTPError("The destination already exists.") }
                try rename(source, destination)
            case "removeTree": try remove(source, type: remoteType(source), depth: 0)
            case "uploadTree": try copy(source, destination, upload: true, depth: 0)
            case "downloadTree": try copy(source, destination, upload: false, depth: 0)
            case "copyRemote":
                guard source != destination, !destination.hasPrefix(source + "/") else {
                    throw FTPError("Choose another destination.")
                }
                let temp = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try files.createDirectory(
                    at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? files.removeItem(at: temp) }
                let staging = temp.path.child("copy")
                try copy(source, staging, upload: false, depth: 0)
                try copy(staging, destination, upload: true, depth: 0)
            default: throw FTPError("Unsupported FTP operation.")
            }
            return [:]
        }
    }

    private func rename(_ source: String, _ destination: String) throws {
        try command(["RNFR " + source, "RNTO " + destination])
    }

    private func remove(_ path: String, type: FileAttributeType?, depth: Int) throws {
        guard depth < 128, path != "/" else { throw FTPError("Cannot remove this folder.") }
        if type == .typeDirectory {
            for item in try entries(path) {
                try check()
                try remove(path.child(item.name), type: item.type, depth: depth + 1)
            }
            try command(["RMD " + path])
        } else {
            try command(["DELE " + path])
        }
    }

    private func copy(
        _ source: String, _ destination: String, upload: Bool, depth: Int, listedType: FileAttributeType? = nil
    ) throws {
        try check()
        guard depth < 128, !source.containsControl, !destination.containsControl else {
            throw FTPError("Unsupported path or folder depth.")
        }
        let type = try upload ? localType(source) : (listedType ?? remoteType(source))
        let existing = try upload ? remoteType(destination) : localType(destination)
        let mismatch = FTPError("Cannot copy a link, special file, or conflicting file and folder.")
        if type == .typeDirectory {
            if let existing {
                guard existing == .typeDirectory else { throw mismatch }
            } else if upload {
                try command(["MKD " + destination])
            } else {
                try files.createDirectory(atPath: destination, withIntermediateDirectories: false)
            }
            if upload {
                for name in try files.contentsOfDirectory(atPath: source) {
                    try copy(source.child(name), destination.child(name), upload: true, depth: depth + 1)
                }
            } else {
                for entry in try entries(source) {
                    try copy(
                        source.child(entry.name), destination.child(entry.name), upload: false, depth: depth + 1,
                        listedType: entry.type)
                }
            }
            return
        }
        guard type == .typeRegular, existing == nil || existing == .typeRegular else { throw mismatch }
        if existing != nil, try !replace(destination.leaf) { return }
        let temp = destination.parentFolder.child(".farcast-" + UUID().uuidString)
        if upload {
            do {
                _ = try transport.perform(temp, listing: nil, commands: [], upload: source, download: nil)
                try check()
                if existing == nil, try remoteType(destination) != nil {
                    throw FTPError("The destination changed during upload.")
                }
                try rename(temp, destination)
            } catch {
                try? command(["DELE " + temp])
                throw error
            }
        } else {
            defer { try? files.removeItem(atPath: temp) }
            _ = try transport.perform(source, listing: nil, commands: [], upload: nil, download: temp)
            try check()
            if existing == nil {
                try files.moveItem(atPath: temp, toPath: destination)
            } else if Darwin.rename(temp, destination) != 0 {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }
}
