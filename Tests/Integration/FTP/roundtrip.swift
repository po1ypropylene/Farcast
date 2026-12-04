import Foundation

@main struct RoundTrip {
    static func main() throws {
        let env = ProcessInfo.processInfo.environment
        let transport = FCFTPTransport(
            host: env["FTP_HOST"]!, port: Int(env["FTP_PORT"]!)!, secure: env["FTP_TLS"] == "yes", username: "fixture",
            password: "")
        transport.tunnelPort = Int(env["FTP_LEASE"] ?? "0")!
        transport.tunnelToken = env["FTP_TOKEN"]
        let client = FTPClient(transport: transport)
        let done = DispatchSemaphore(value: 0)
        var failure: String?
        var names: [String] = []
        client.onConnect = { error, _ in
            failure = error
            done.signal()
        }
        client.onFiles = { _, result, error in
            failure = error
            names = (result["entries"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
            done.signal()
        }
        func wait(_ expectFailure: Bool = false) {
            precondition(done.wait(timeout: .now() + 20) == .success)
            precondition((failure != nil) == expectFailure, failure ?? "Unexpected success")
        }
        client.connect()
        if env["FTP_REJECT"] == "yes" {
            wait(true)
            return
        }
        wait()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("sample")
        let content = Data([0, 10, 13, 255])
        try content.write(to: file)
        let remote = "/sample #1"
        func run(_ operation: String, _ source: String, _ destination: String = "") {
            client.fileOperation(operation, source: source, destination: destination, move: false, requestID: "test")
            wait()
        }
        run("uploadTree", file.path, remote)
        client.listDirectory(".", requestID: "list")
        wait()
        precondition(names == ["sample #1"])
        client.onFileConflict = { [weak client] token, _ in client?.resolveFileConflict(token, overwrite: true) }
        try Data().write(to: file)
        run("downloadTree", remote, file.path)
        let received = try Data(contentsOf: file)
        precondition(received == content)
        client.onFileConflict = { [weak client] _, _ in client?.cancelFiles() }
        client.fileOperation("downloadTree", source: remote, destination: file.path, move: false, requestID: "cancel")
        wait(true)
        let preserved = try Data(contentsOf: file)
        precondition(preserved == content)
        run("removeTree", remote)
        let nested = folder.appendingPathComponent("nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
        try content.write(to: nested.appendingPathComponent("sample #1"))
        run("uploadTree", nested.path, "/folder")
        let copy = folder.appendingPathComponent("copy")
        run("downloadTree", "/folder", copy.path)
        let nestedBytes = try Data(contentsOf: copy.appendingPathComponent("sample #1"))
        precondition(nestedBytes == content)
        run("removeTree", "/folder")
        client.listDirectory("/", requestID: "list")
        wait()
        precondition(names.isEmpty)
    }
}
