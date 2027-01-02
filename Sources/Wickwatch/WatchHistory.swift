import Foundation

/// Intervals are earned only while the desktop app holds an assertion. An open
/// interval lives in LampState, so a crash cannot count time until the next launch.
struct WatchHistory {
    static let preference = "watchHistory.intervals.v1"
    private(set) var intervals: [DateInterval] = []

    struct Segment: Identifiable {
        let start: Date
        let end: Date
        let ongoing: Bool
        var id: Date { start }
        var duration: TimeInterval { end.timeIntervalSince(start) }
    }

    struct Day: Identifiable {
        let date: Date
        let end: Date
        let segments: [Segment]
        var id: Date { date }
        var duration: TimeInterval { segments.reduce(0) { $0 + $1.duration } }
    }

    init(prefs: UserDefaults, now: Date = Date(), calendar: Calendar = .current) {
        guard let data = prefs.data(forKey: Self.preference),
              let saved = try? PropertyListDecoder().decode([DateInterval].self, from: data) else { return }
        intervals = saved
        prune(in: prefs, asOf: now, calendar: calendar)
    }

    private func localDays(asOf now: Date, calendar: Calendar) -> [DateInterval] {
        var result: [DateInterval] = []
        var cursor = now
        for _ in 0..<7 {
            guard let day = calendar.dateInterval(of: .day, for: cursor) else { break }
            result.append(day)
            // A local day can start at 01:00. Step into the previous day, then resolve its own start.
            cursor = day.start.addingTimeInterval(-1)
        }
        return result
    }

    mutating func prune(in prefs: UserDefaults, asOf now: Date, calendar: Calendar = .current) {
        guard let oldest = localDays(asOf: now, calendar: calendar).last?.start else { return }
        guard intervals.contains(where: { $0.start < oldest }) else { return }
        intervals = intervals.compactMap {
            $0.end > oldest ? DateInterval(start: max(oldest, $0.start), end: $0.end) : nil
        }
        save(to: prefs)
    }

    mutating func record(start: Date, end: Date, in prefs: UserDefaults, calendar: Calendar = .current) {
        guard end > start else { return }
        guard let oldest = localDays(asOf: end, calendar: calendar).last?.start else { return }
        var ranges = intervals.filter { $0.end > oldest }
        ranges.append(DateInterval(start: max(start, oldest), end: end))
        // A backwards clock change can result in overlapping wall-clock ranges.
        // Merge intersections so each displayed second is counted only once.
        intervals = []
        for range in ranges.sorted(by: { $0.start < $1.start }) {
            let clipped = DateInterval(start: max(range.start, oldest), end: range.end)
            if let last = intervals.last, clipped.start < last.end {
                intervals[intervals.count - 1] = DateInterval(start: last.start, end: max(last.end, clipped.end))
            } else {
                intervals.append(clipped)
            }
        }
        save(to: prefs)
    }

    private func save(to prefs: UserDefaults) {
        if intervals.isEmpty {
            prefs.removeObject(forKey: Self.preference)
        } else if let data = try? PropertyListEncoder().encode(intervals) {
            prefs.set(data, forKey: Self.preference)
        }
    }

    /// Calendar days (not 24-hour slices) handle timezone changes and both DST transitions.
    func days(ongoingSince: Date?, asOf now: Date, calendar: Calendar = .current) -> [Day] {
        localDays(asOf: now, calendar: calendar).map { boundary in
            let day = boundary.start, next = boundary.end
            let until = min(next, now)
            var segments = intervals.compactMap { range -> Segment? in
                let start = max(range.start, day), end = min(range.end, until)
                guard end > start else { return nil }
                return Segment(start: start, end: end, ongoing: false)
            }
            if let ongoingSince, ongoingSince <= until {
                let activeToday = now < next
                let start = max(ongoingSince, day)
                if until > start || activeToday {
                    // Keep projections coherent if the wall clock moved back into a previous session.
                    let first = segments.firstIndex(where: { $0.end > start })
                    let mergedStart = first.map { min(segments[$0].start, start) } ?? start
                    if let first { segments.removeSubrange(first...) }
                    segments.append(Segment(start: mergedStart, end: until, ongoing: activeToday))
                }
            }
            return Day(date: day, end: next, segments: segments.reversed())
        }
    }
}
