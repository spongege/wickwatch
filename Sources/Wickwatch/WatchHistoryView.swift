import SwiftUI

struct WatchHistoryView: View {
    @ObservedObject var model: LampState
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.panelPalette) private var palette

    var body: some View {
        if model.sessionBegan != nil {
            TimelineView(.everyMinute) { tick in history(at: tick.date) }
        } else {
            history(at: Date())
        }
    }

    @ViewBuilder private func history(at now: Date) -> some View {
        let days = model.watchHistory.days(ongoingSince: model.sessionBegan, asOf: now, calendar: calendar)
        let recorded = days.filter { !$0.segments.isEmpty }
        HStack {
            Text(tr("Last 7 days", "近 7 天守候")).font(.headline)
            Spacer()
            Text(duration(recorded.reduce(0) { $0 + $1.duration }))
                .monospacedDigit().foregroundStyle(palette.accent)
        }
        if recorded.isEmpty {
            PanelCard {
                Label(tr("No watch intervals yet", "暂无守候时间段"), systemImage: "clock")
                    .font(.headline)
                Text(tr("The next desktop watch will appear here as soon as it starts.",
                        "下次桌面守候开始后，这里就会显示起止时间。"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        } else {
            ForEach(recorded) { day in
                let zone = calendar.timeZone
                let showOffset = zone.secondsFromGMT(for: day.date) != zone.secondsFromGMT(for: day.end.addingTimeInterval(-1))
                PanelCard {
                    HStack(alignment: .firstTextBaseline) {
                        Text(dayTitle(day.date, now: now)).font(.headline)
                        Spacer()
                        let count = day.segments.count
                        let runs = tr(count == 1 ? "1 interval" : "\(count) intervals", "\(count) 段")
                        Text(runs + " · " + duration(day.duration)).font(.subheadline).monospacedDigit()
                    }
                    dayTimeline(day)
                    ForEach(day.segments) { segment in
                        Divider()
                        HStack {
                            let start = clock(segment.start, showOffset: showOffset)
                            let end = segment.end == day.end ? "24:00" : clock(segment.end, showOffset: showOffset)
                            let label = segment.ongoing ? start + tr(" – Now", " – 至今") : start + " – " + end
                            Text(label).font(.body.monospacedDigit())
                            Spacer()
                            if segment.ongoing {
                                Text(tr("In progress", "进行中"))
                                    .font(.caption.weight(.semibold)).foregroundStyle(palette.accent)
                            }
                            Text(duration(segment.duration))
                                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func dayTimeline(_ day: WatchHistory.Day) -> some View {
        VStack(spacing: 3) {
            Canvas { context, size in
                let bounds = CGRect(origin: .zero, size: size)
                let track = Path(roundedRect: bounds, cornerRadius: size.height / 2)
                context.fill(track, with: .color(palette.border.opacity(0.3)))
                context.clip(to: track)
                let scale = size.width / CGFloat(day.end.timeIntervalSince(day.date))
                for segment in day.segments {
                    let x = CGFloat(segment.start.timeIntervalSince(day.date)) * scale
                    let width = max(2, CGFloat(segment.duration) * scale)
                    let rect = CGRect(x: min(x, max(0, size.width - 2)), y: 0, width: width, height: size.height)
                    context.fill(Path(rect), with: .color(palette.accent))
                }
            }
            .frame(height: 5)
            HStack {
                Text(verbatim: String(format: "%02d:%02d", calendar.component(.hour, from: day.date),
                                      calendar.component(.minute, from: day.date)))
                Spacer()
                Text(verbatim: "24:00")
            }
            .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityHidden(true) // The rows below expose the same intervals as text.
    }

    private func dayTitle(_ date: Date, now: Date) -> String {
        let dateLabel = date.formatted(.dateTime.locale(locale).month(.abbreviated).day())
        if calendar.isDate(date, inSameDayAs: now) { return tr("Today", "今天") + " · " + dateLabel }
        if let previous = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: previous) { return tr("Yesterday", "昨天") + " · " + dateLabel }
        return date.formatted(.dateTime.locale(locale).month(.abbreviated).day().weekday(.abbreviated))
    }

    private func clock(_ date: Date, showOffset: Bool) -> String {
        let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale,
                                                   calendar: calendar, timeZone: calendar.timeZone))
        guard showOffset else { return time }
        let minutes = calendar.timeZone.secondsFromGMT(for: date) / 60
        let offset = String(format: "%02d:%02d", abs(minutes) / 60, abs(minutes) % 60)
        return time + " UTC" + (minutes < 0 ? "−" : "+") + offset
    }

    private func duration(_ seconds: TimeInterval) -> String {
        if seconds == 0 { return tr("0 min", "0 分钟") }
        let minutes = Int(seconds / 60)
        if minutes == 0 { return tr("<1 min", "不足 1 分钟") }
        let hours = minutes / 60, remainder = minutes % 60
        if hours == 0 { return tr("\(minutes) min", "\(minutes) 分钟") }
        if remainder == 0 { return tr("\(hours) hr", "\(hours) 小时") }
        return tr("\(hours) hr \(remainder) min", "\(hours) 小时 \(remainder) 分钟")
    }
}
