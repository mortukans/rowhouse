import Foundation
import UserNotifications

/// One local reminder a day for the daily puzzle. No push server, no other notifications.
/// The player is asked from day 3 on (remote config "reminders.askFromDay", never below 3), right after solving a
/// daily puzzle, and only once. Day 1 is the install day (DayClock).
@MainActor
final class Notifications {
    private let save: SaveStore
    private let config: RemoteConfig
    private let analytics: AnalyticsLogging
    private let idPrefix = "daily_reminder_"

    /// Rowhouse's words from strings.en.json: title "daily.title", body "home.dailyNew".
    /// The game may still set its own texts before the next `reschedule()`.
    var title = "Daily Block"
    var body = "New board today"

    init(save: SaveStore, config: RemoteConfig, analytics: AnalyticsLogging, bundle: Bundle = .main) {
        self.save = save
        self.config = config
        self.analytics = analytics
        if let words = Notifications.loadWords(bundle: bundle) {
            title = words.title
            body = words.body
        }
    }

    /// Reads the reminder text from the bundled strings.en.json, so it follows the designer's wording.
    private static func loadWords(bundle: Bundle) -> (title: String, body: String)? {
        guard let url = bundle.url(forResource: "strings.en", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let daily = root["daily"] as? [String: Any],
              let home = root["home"] as? [String: Any],
              let title = daily["title"] as? String, !title.isEmpty,
              let body = home["dailyNew"] as? String, !body.isEmpty else { return nil }
        return (title, body)
    }

    /// Should the game show its own friendly question now? Show iOS's question only after a yes to that one.
    func shouldOfferReminder(now: Date = Date()) -> Bool {
        let day = DayClock.dayNumber(of: now, installedAt: save.data.installedAt)
        return !save.data.reminderAsked && day >= config.values.reminders.askFromDay
    }

    func declineReminder() {
        save.update { $0.reminderAsked = true }
    }

    /// Also use this for the switch in Settings. Returns false if iOS does not allow it.
    @discardableResult
    func turnOn() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        save.update { data in
            data.reminderAsked = true
            data.settings.reminderOn = granted
        }
        analytics.log(.reminderAsked(granted: granted))
        reschedule()
        return granted
    }

    func turnOff() {
        save.update { $0.settings.reminderOn = false }
        reschedule()
    }

    /// Plans the next few days again. Call at launch, after a daily win and when going to the background.
    /// Today is skipped when the puzzle is already solved.
    func reschedule(now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        let rules = config.values.reminders
        let oldIDs = (0...14).map { "\(idPrefix)\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: oldIDs)
        guard save.data.settings.reminderOn else { return }

        let calendar = DayClock.calendar
        let isDoneToday = save.data.dailyDoneKeys.contains(DayClock.key(for: now))
        for offset in 0...rules.daysAhead {
            if offset == 0 && isDoneToday { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            var parts = calendar.dateComponents([.year, .month, .day], from: day)
            parts.hour = rules.hour
            parts.minute = rules.minute
            guard let fireDate = calendar.date(from: parts), fireDate > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(
                identifier: "\(idPrefix)\(offset)", content: content, trigger: trigger))
        }
    }
}
