import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import IOKit.ps

// Capture the app-local language at launch so already-created AppKit menu items
// and SwiftUI controls always use the same language until the next process starts.
private let usesChineseInterface = (
    InterfaceLanguage(rawValue: UserDefaults.standard.string(forKey: InterfaceLanguage.preference) ?? "") ?? .system
).usesChinese(preferred: Locale.preferredLanguages.first)

func tr(_ english: String, _ chinese: String) -> String {
    usesChineseInterface ? chinese : english
}

final class PowerLease {
    private var id: IOPMAssertionID = 0
    private var current: String?
    func apply(awake: Bool, display: Bool) -> Bool {
        guard awake else { release(); return true }
        let kind = display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        if current == kind { return true }
        var replacement: IOPMAssertionID = 0
        guard IOPMAssertionCreateWithName(kind as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Wickwatch session" as CFString, &replacement) == kIOReturnSuccess else {
            release()
            return false
        }
        release()
        id = replacement
        current = kind
        return true
    }
    func release() {
        if current != nil { IOPMAssertionRelease(id) }
        current = nil
    }
    deinit { release() }
}

enum Mac {
    private static func processListing(columns: String) throws -> String {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-U", String(getuid()), "-o", columns]
        task.standardOutput = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0, let body = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadUnknown)
        }
        return body
    }

    static func sample() throws -> [ProcessRow] {
        let snapshot = try processListing(columns: "pid=,ppid=,time=,comm=")
        return snapshot.split(separator: "\n").compactMap(ProcessRow.parse)
    }

    static func presentAgents(names: Set<String>) throws -> [String] {
        let listing = try processListing(columns: "comm=")
        return matchPresentAgents(in: listing, names: names)
    }

    static func matchPresentAgents(in listing: String, names: Set<String>) -> [String] {
        let paths = listing.split(separator: "\n")
        return ProcessScanner.matches(paths.lazy.map(ProcessRow.executableName), names: names)
    }

    static func limitedPower(at percent: Int) -> Bool {
        let heat = ProcessInfo.processInfo.thermalState
        if heat == .serious || heat == .critical { return true }
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let items = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return items.contains { item in
            guard let values = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  values[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue,
                  let charge = values[kIOPSCurrentCapacityKey] as? Double,
                  let capacity = values[kIOPSMaxCapacityKey] as? Double, capacity > 0 else { return false }
            return charge * 100 <= capacity * Double(percent)
        }
    }
}
