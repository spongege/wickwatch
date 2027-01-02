import Darwin
import Foundation
import IOKit.ps
import IOKit.pwr_mgt

struct SystemTelemetry: Equatable {
    let batteryPercent: Int?
    let isOnAC: Bool
    let isCharging: Bool
    let thermal: ProcessInfo.ThermalState

    var thermalLabel: String {
        switch thermal {
        case .nominal: return tr("Cool", "温度正常")
        case .fair: return tr("Warm", "偏温")
        case .serious: return tr("Hot", "高温")
        case .critical: return tr("Critical", "过热")
        @unknown default: return tr("Cool", "温度正常")
        }
    }

    var isHot: Bool { thermal == .serious || thermal == .critical }

    static func current() -> Self {
        let thermal = ProcessInfo.processInfo.thermalState
        var percent: Int?
        var isOnAC = true
        var isCharging = false
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() {
            if let sourceType = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as String? {
                isOnAC = sourceType == kIOPMACPowerKey
            }
            if let items = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
                for item in items {
                    guard let values = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? [String: Any],
                          values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                          let current = values[kIOPSCurrentCapacityKey] as? Double,
                          let maxCap = values[kIOPSMaxCapacityKey] as? Double, maxCap > 0 else { continue }
                    percent = max(0, min(100, Int((current * 100 / maxCap).rounded())))
                    isCharging = (values[kIOPSIsChargingKey] as? Bool) == true
                    if let state = values[kIOPSPowerSourceStateKey] as? String {
                        isOnAC = state == kIOPSACPowerValue
                    }
                    break
                }
            }
        }
        return Self(batteryPercent: percent, isOnAC: isOnAC, isCharging: isCharging, thermal: thermal)
    }
}

struct PowerAssertionEntry: Identifiable, Equatable {
    let id: String
    let pid: Int
    let processName: String
    let assertionType: String
    let reason: String
    let isWickwatch: Bool

    var shortType: String {
        switch assertionType {
        case "PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion":
            return tr("Display", "防熄屏")
        case "PreventUserIdleSystemSleep", "NoIdleSleepAssertion":
            return tr("System", "防休眠")
        case "PreventSystemSleep":
            return tr("Forced", "强制唤醒")
        case "UserIsActive":
            return tr("Active", "用户活动")
        case "BackgroundTask", "ApplePushServiceTask":
            return tr("Background", "后台任务")
        default:
            return assertionType
        }
    }

    static func activeAssertions() -> [Self] {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let dict = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return []
        }
        let myPID = Int(getpid())
        var entries = [Self]()
        var seen = Set<String>()
        for (pidNum, assertions) in dict {
            let pid = pidNum.intValue
            let procName = processName(for: pid)
            for item in assertions {
                let rawType = (item["AssertType"] as? String) ?? ""
                // Focus on sleep-blocking assertions rather than internal power metadata.
                guard rawType.contains("Sleep") || rawType == "UserIsActive" || rawType == "BackgroundTask" else {
                    continue
                }
                let reason = (item["AssertName"] as? String) ?? ""
                let key = "\(pid)|\(rawType)|\(reason)"
                guard seen.insert(key).inserted else { continue }
                entries.append(Self(
                    id: key,
                    pid: pid,
                    processName: procName,
                    assertionType: rawType,
                    reason: reason,
                    isWickwatch: pid == myPID || procName.lowercased() == "wickwatch"
                ))
            }
        }
        return entries.sorted { lhs, rhs in
            if lhs.isWickwatch != rhs.isWickwatch { return lhs.isWickwatch }
            if lhs.processName != rhs.processName {
                return lhs.processName.localizedCaseInsensitiveCompare(rhs.processName) == .orderedAscending
            }
            return lhs.pid < rhs.pid
        }
    }

    private static func processName(for pid: Int) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        let length = proc_name(Int32(pid), &buffer, UInt32(buffer.count))
        if length > 0 { return String(cString: buffer) }
        return "PID \(pid)"
    }
}

struct DailyWatchStats: Equatable {
    private enum Key {
        static let day = "dailyWatch.day"
        static let seconds = "dailyWatch.seconds"
        static let sessions = "dailyWatch.sessions"
    }

    let day: String
    let totalSeconds: TimeInterval
    let sessionCount: Int

    var totalMinutes: Int { Int((totalSeconds / 60).rounded()) }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    static func load(from prefs: UserDefaults, now: Date = Date(), calendar: Calendar = .current) -> Self {
        let today = dayKey(for: now, calendar: calendar)
        if prefs.string(forKey: Key.day) == today {
            return Self(
                day: today,
                totalSeconds: max(0, prefs.double(forKey: Key.seconds)),
                sessionCount: max(0, prefs.integer(forKey: Key.sessions))
            )
        }
        return Self(day: today, totalSeconds: 0, sessionCount: 0)
    }

    @discardableResult
    static func record(start: Date, end: Date, in prefs: UserDefaults,
                       calendar: Calendar = .current) -> Self {
        let dayStart = calendar.startOfDay(for: end)
        return record(duration: end.timeIntervalSince(max(start, dayStart)), in: prefs, now: end, calendar: calendar)
    }

    @discardableResult
    static func record(duration: TimeInterval, in prefs: UserDefaults, now: Date = Date(),
                       calendar: Calendar = .current) -> Self {
        guard duration >= 1 else { return load(from: prefs, now: now, calendar: calendar) }
        let current = load(from: prefs, now: now, calendar: calendar)
        let updated = Self(
            day: current.day,
            totalSeconds: current.totalSeconds + duration,
            sessionCount: current.sessionCount + 1
        )
        prefs.set(updated.day, forKey: Key.day)
        prefs.set(updated.totalSeconds, forKey: Key.seconds)
        prefs.set(updated.sessionCount, forKey: Key.sessions)
        return updated
    }
}

enum ScreenSharingProbe {
    /// Non-blocking check whether macOS Screen Sharing (RFB/VNC) is listening on loopback TCP port 5900.
    static func isListeningOnLoopback(port: UInt16 = 5900, timeoutMs: Int32 = 120) -> Bool {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 { _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK) }

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if result == 0 { return true }
        guard errno == EINPROGRESS else { return false }

        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        guard Darwin.poll(&pfd, 1, timeoutMs) > 0, (pfd.revents & Int16(POLLOUT)) != 0 else { return false }
        var sockErr: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &sockErr, &len) == 0 else { return false }
        return sockErr == 0
    }
}
