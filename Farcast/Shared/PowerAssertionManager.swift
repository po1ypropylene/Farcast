import Foundation
import IOKit.pwr_mgt
import OSLog

@MainActor final class PowerAssertionManager {
    static let shared = PowerAssertionManager()
    private struct Entry {
        let system: IOPMAssertionID
        var display: IOPMAssertionID?
    }
    private var entries: [UUID: Entry] = [:]
    private let logger = Logger(subsystem: "com.peterpo.farcast", category: "Power")

    func isActive(sessionID: UUID) -> Bool { entries[sessionID] != nil }

    private func create(_ type: String, name: String) -> IOPMAssertionID? {
        var id: IOPMAssertionID = 0
        let reason = String(localized: "Farcast: keeping awake for \(name)")
        let result = IOPMAssertionCreateWithName(
            type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id)
        guard result == kIOReturnSuccess else {
            logger.error("Power assertion creation failed: \(result)")
            return nil
        }
        return id
    }

    private func drop(_ id: IOPMAssertionID) {
        let result = IOPMAssertionRelease(id)
        if result != kIOReturnSuccess { logger.error("Power assertion release failed: \(result)") }
    }

    func acquire(sessionID: UUID, name: String, keepDisplayOn: Bool) -> Bool {
        var entry: Entry
        if let existing = entries[sessionID] {
            entry = existing
        } else {
            guard let system = create(kIOPMAssertionTypePreventUserIdleSystemSleep, name: name) else { return false }
            entry = Entry(system: system)
        }
        if keepDisplayOn && entry.display == nil {
            guard let display = create(kIOPMAssertionTypePreventUserIdleDisplaySleep, name: name) else {
                if entries[sessionID] == nil { drop(entry.system) }
                return false
            }
            entry.display = display
        } else if !keepDisplayOn, let display = entry.display {
            drop(display)
            entry.display = nil
        }
        entries[sessionID] = entry
        return true
    }

    func release(sessionID: UUID) {
        guard let entry = entries.removeValue(forKey: sessionID) else { return }
        if let display = entry.display { drop(display) }
        drop(entry.system)
    }

    func releaseAll() {
        for id in entries.keys { release(sessionID: id) }
    }
}
