import XCTest

@testable import FarcastCore

final class PowerAssertionTests: XCTestCase {
    @MainActor func testIndependentAssertions() async throws {
        let manager = PowerAssertionManager()
        defer { manager.releaseAll() }
        let a = UUID()
        let b = UUID()
        func assertions(_ id: UUID) throws -> [String] {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            process.arguments = ["-g", "assertions"]
            let output = Pipe()
            process.standardOutput = output
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self).components(separatedBy: "\n").filter {
                $0.contains(id.uuidString)
            }
        }
        for _ in 0..<3 {
            XCTAssertTrue(manager.acquire(sessionID: a, name: a.uuidString, keepDisplayOn: false))
        }
        XCTAssertTrue(manager.isActive(sessionID: a))
        XCTAssertEqual(try assertions(a).count, 1)
        XCTAssertTrue(manager.acquire(sessionID: a, name: a.uuidString, keepDisplayOn: true))
        XCTAssertEqual(try assertions(a).count, 2)
        XCTAssertTrue(try assertions(a).contains { $0.contains("PreventUserIdleDisplaySleep") })
        XCTAssertTrue(manager.acquire(sessionID: a, name: a.uuidString, keepDisplayOn: false))
        XCTAssertEqual(try assertions(a).count, 1)
        XCTAssertTrue(try assertions(a).contains { $0.contains("PreventUserIdleSystemSleep") })
        XCTAssertTrue(manager.acquire(sessionID: b, name: b.uuidString, keepDisplayOn: true))
        manager.release(sessionID: a)
        manager.release(sessionID: a)
        XCTAssertFalse(manager.isActive(sessionID: a))
        XCTAssertTrue(try assertions(a).isEmpty)
        XCTAssertEqual(try assertions(b).count, 2)
        manager.releaseAll()
        XCTAssertTrue(try assertions(b).isEmpty)
    }

    func testProfileDefaults() {
        let saved = SavedConnection(draft: ConnectionDraft())
        saved.keepAwakeOnConnect = nil
        saved.keepDisplayOn = nil
        var draft = ConnectionDraft(saved)
        XCTAssertFalse(draft.keepAwakeOnConnect || draft.keepDisplayOn)
        draft.keepAwakeOnConnect = true
        draft.keepDisplayOn = true
        saved.update(from: draft)
        XCTAssertTrue(ConnectionDraft(saved).keepAwakeOnConnect)
        XCTAssertTrue(ConnectionDraft(saved.duplicate()).keepDisplayOn)
    }
}
