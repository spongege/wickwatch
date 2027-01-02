import Foundation

func parseSessionTime(_ input: String) -> DateComponents? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        .folding(options: .widthInsensitive, locale: nil)
    let digits = text.replacingOccurrences(of: ":", with: "")
    guard (3...4).contains(digits.count),
          digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
    let hours = digits.dropLast(2), minutes = digits.suffix(2)
    guard text == digits || text == "\(hours):\(minutes)",
          let hour = Int(hours), hour < 24, let minute = Int(minutes), minute < 60 else { return nil }
    return DateComponents(hour: hour, minute: minute, second: 0)
}

enum SessionDeadlineDay: CaseIterable {
    case next, tomorrow

    func deadline(clock: DateComponents, after now: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: now)
        if self == .next, let result = occurrences(of: clock, on: today, calendar: calendar).first(where: { $0 > now }) {
            return result
        }
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        return occurrences(of: clock, on: tomorrow, calendar: calendar).first(where: { $0 > now })
    }
}

/// A local clock minute in a DST transition can map to zero or two instants.
private func occurrences(of clock: DateComponents, on day: Date, calendar: Calendar) -> [Date] {
    let start = calendar.startOfDay(for: day).addingTimeInterval(-1)
    var result: [Date] = []
    for repeated in [Calendar.RepeatedTimePolicy.first, .last] {
        if let date = calendar.nextDate(after: start, matching: clock, matchingPolicy: .strict,
                                        repeatedTimePolicy: repeated, direction: .forward),
           calendar.isDate(date, inSameDayAs: day), result.last != date {
            result.append(date)
        }
    }
    return result
}

enum CommandDeadline {
    /// Dates copied by the UI use Gregorian ISO year-month-day even if the user's
    /// preferred calendar differs. The time is interpreted in the local time zone.
    static func dayString(_ date: Date, in zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
    }

    static func onDate(_ text: String, clock: DateComponents, after now: Date, in zone: TimeZone) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        // Validate by round trip: Foundation normalizes e.g. February 31 into March.
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              dayString(date, in: zone) == text else { return nil }
        return occurrences(of: clock, on: date, calendar: calendar).first(where: { $0 > now })
    }

    /// Parse the canonical UTC spelling generated for a deadline in a repeated
    /// local hour. A dated timestamp never rolls forward after it has expired.
    static func exact(_ text: String, after now: Date) -> Date? {
        let format = ISO8601DateFormatter()
        guard let date = format.date(from: text), format.string(from: date) == text, date > now else { return nil }
        return date
    }

    static func arguments(for deadline: Date, calendar: Calendar) -> [String] {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: deadline)
        let hhmm = String(format: "%02d:%02d", parts.hour!, parts.minute!)
        let day = dayString(deadline, in: calendar.timeZone)
        // Only use the friendly time spelling when it selects this exact instant.
        if parts.second == 0, let clock = parseSessionTime(hhmm),
           occurrences(of: clock, on: deadline, calendar: calendar) == [deadline] {
            return ["--until", hhmm, "--on", day]
        }
        let wholeSecond = Date(timeIntervalSince1970: ceil(deadline.timeIntervalSince1970))
        return ["--until", ISO8601DateFormatter().string(from: wholeSecond)]
    }
}
