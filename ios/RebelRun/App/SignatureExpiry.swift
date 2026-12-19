import Foundation
import UserNotifications

/// Sideloaded with a free Apple ID, Rebel Run stops opening 7 days after it was installed.
/// This reads the expiry from the install's provisioning profile and reminds the pilot to re-install in time.
@MainActor
enum SignatureExpiry {
    struct Reminder: Equatable { var id: String; var date: Date; var title: String; var body: String }

    private static let prefix = "signature-expiry-"
    private static let key = "expiryReminders"

    static var expiration: Date? { ProvisioningInfo.current?.expiration }

    /// Free-account installs last 7 days; anything longer (a paid developer account) doesn't need nagging.
    static func isShortLived(_ expiration: Date?, now: Date = Date()) -> Bool {
        guard let expiration else { return false }
        return expiration.timeIntervalSince(now) < 10 * 86_400
    }

    static var remindersEnabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// Whole days left, rounded down (0 on the last day), or nil when not sideloaded.
    static func daysLeft(_ expiration: Date?, now: Date = Date()) -> Int? {
        guard let expiration else { return nil }
        return max(0, Int(expiration.timeIntervalSince(now) / 86_400))
    }

    static func describe(_ expiration: Date, now: Date = Date()) -> String {
        let when = expiration.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
        let seconds = expiration.timeIntervalSince(now)
        if seconds <= 0 { return "Expired \(when)" }
        if seconds < 86_400 { return "Expires today, \(expiration.formatted(date: .omitted, time: .shortened))" }
        let days = Int(seconds / 86_400)
        return "Expires \(when) (in \(days) day\(days == 1 ? "" : "s"))"
    }

    /// A day before and three hours before the expiry, skipping any that are already past.
    static func reminders(expiration: Date, now: Date = Date()) -> [Reminder] {
        let time = expiration.formatted(date: .omitted, time: .shortened)
        let all = [
            Reminder(id: prefix + "day", date: expiration.addingTimeInterval(-86_400),
                     title: "Rebel Run needs a refresh tomorrow",
                     body: "Its 7-day signature runs out tomorrow at \(time). Re-install it with Sideloadly to keep flying; your data stays on the server."),
            Reminder(id: prefix + "hours", date: expiration.addingTimeInterval(-3 * 3_600),
                     title: "Rebel Run expires in 3 hours",
                     body: "Connect your iPhone to the Mac and re-install the IPA with Sideloadly before \(time)."),
        ]
        return all.filter { $0.date > now }
    }

    /// Re-plans the reminders. Only asks for notification permission when `ask` is true (from Settings).
    static func reschedule(ask: Bool = false) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard remindersEnabled, let expiration, isShortLived(expiration) else { return }
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined && ask {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        guard status == .authorized || status == .provisional else { return }
        for r in reminders(expiration: expiration) {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = .default
            content.threadIdentifier = "signature"
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: r.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
    }
}
