import AppKit
import CoreGraphics
import IOKit.pwr_mgt
import IOKit.ps
import SystemConfiguration

func tr(_ english: String, _ chinese: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("zh") == true ? chinese : english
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
    static func sample() throws -> [ProcessRow] {
        let task = Process()
        let pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-U", String(getuid()), "-o", "pid=,ppid=,time=,comm="]
        task.standardOutput = pipe
        try task.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0, let body = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadUnknown)
        }
        return body.split(separator: "\n").compactMap(ProcessRow.parse)
    }

    static var limitedPower: Bool {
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
            return charge / capacity <= 0.20
        }
    }

    static var sharingURL: URL? {
        guard let name = SCDynamicStoreCopyLocalHostName(nil) as String? else { return nil }
        return RemoteAddress.url(host: name + ".local")
    }
}
