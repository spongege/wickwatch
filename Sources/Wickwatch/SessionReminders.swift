import Foundation
import UserNotifications

@MainActor
protocol SessionReminderDelivery: AnyObject {
    var onExtend: ((String) -> Void)? { get set }
    func isAllowed(requestIfNeeded: Bool) async throws -> Bool
    func clearStale(keeping: @escaping @MainActor (String) -> Bool)
    func schedule(id: String, deadline: Date, due: Date) async throws
    func cancel(id: String)
}

/// Exactly one reminder belongs to the current deadline. Each replacement gets a new
/// identifier so late delivery, old action clicks and an in-flight add cannot revive it.
@MainActor
final class SessionReminders {
    private let delivery: any SessionReminderDelivery
    private let onError: (String) -> Void
    private var deadline: Date?
    private var requestID: String?
    static let prefix = "Wickwatch.manual-ending."

    init(delivery: any SessionReminderDelivery, onExtend: @escaping (Date) -> Void,
         onError: @escaping (String) -> Void) {
        self.delivery = delivery
        self.onError = onError
        delivery.onExtend = { [weak self] id in
            guard let self, self.requestID == id, let deadline = self.deadline,
                  deadline > Date() else { return }
            onExtend(deadline)
        }
        delivery.clearStale { [weak self] id in self?.requestID == id }
    }

    func setDeadline(_ selected: Date?) {
        let finite = selected == .distantFuture ? nil : selected
        guard finite != deadline else { return }
        if let requestID { delivery.cancel(id: requestID) }
        requestID = nil
        deadline = finite
        guard let finite else { return }
        let due = finite.addingTimeInterval(-300)
        guard due > Date() else { return }
        let id = Self.prefix + UUID().uuidString
        requestID = id
        let delivery = self.delivery
        Task { [weak self] in
            guard self?.requestID == id else { return }
            do {
                try await delivery.schedule(id: id, deadline: finite, due: due)
                if self?.requestID != id { delivery.cancel(id: id) }
            } catch {
                guard let self, self.requestID == id else { return }
                self.requestID = nil
                self.onError(error.localizedDescription)
            }
        }
    }
}

@MainActor
final class MacSessionReminderDelivery: NSObject, SessionReminderDelivery, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private static let category = "Wickwatch.manual-ending"
    private nonisolated static let extendAction = "Wickwatch.extend-manual-15"
    var onExtend: ((String) -> Void)?

    override init() {
        super.init()
        center.delegate = self
        let extend = UNNotificationAction(identifier: Self.extendAction,
                                          title: tr("Extend 15 minutes", "延长 15 分钟"), options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.category, actions: [extend],
                                                                 intentIdentifiers: [], options: [])])
    }

    func isAllowed(requestIfNeeded: Bool) async throws -> Bool {
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined, requestIfNeeded {
            return try await center.requestAuthorization(options: [.alert])
        }
        return status == .authorized || status == .provisional
    }

    func clearStale(keeping: @escaping @MainActor (String) -> Bool) {
        Task { [weak self] in
            guard let self else { return }
            let pending = await center.pendingNotificationRequests()
            let delivered = await center.deliveredNotifications()
            guard center.delegate === self else { return }
            let ids = Set(pending.map(\.identifier) + delivered.map { $0.request.identifier })
            for id in ids where id.hasPrefix(SessionReminders.prefix) && !keeping(id) { cancel(id: id) }
        }
    }

    func schedule(id: String, deadline: Date, due: Date) async throws {
        let content = UNMutableNotificationContent()
        content.title = tr("5 minutes of manual watch remaining", "手动守候还剩 5 分钟")
        let time = deadline.formatted(date: .omitted, time: .shortened)
        content.body = tr("The current manual session ends at ", "本次手动守候将结束于 ") + time
        content.categoryIdentifier = Self.category
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: due)
        when.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func cancel(id: String) {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == Self.extendAction else { return }
        let id = response.notification.request.identifier
        await MainActor.run { onExtend?(id) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
