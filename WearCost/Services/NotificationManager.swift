import Foundation
import Combine
import UserNotifications

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    private let reminderIdentifier = "wearcost_nightly_reminder"
    private let forgottenIdentifierPrefix = "wearcost_forgotten_"

    @Published var isAuthorized: Bool = false
    /// iOS only shows the permission prompt once; after a denial the user has to go through Settings.
    @Published var isDenied: Bool = false
    @Published var isReminderEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isReminderEnabled, forKey: "wearcost_reminder_enabled")
            if isReminderEnabled {
                scheduleReminder(at: reminderTime)
            } else {
                cancelReminder()
            }
        }
    }
    @Published var reminderTime: Date {
        didSet {
            UserDefaults.standard.set(reminderTime.timeIntervalSince1970, forKey: "wearcost_reminder_time")
            if isReminderEnabled {
                scheduleReminder(at: reminderTime)
            }
        }
    }

    /// The schedule itself is set by `refreshForgottenReminders`, which needs the wardrobe.
    @Published var isForgottenReminderEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isForgottenReminderEnabled, forKey: "wearcost_forgotten_reminder_enabled")
        }
    }

    var wantsNotifications: Bool { isReminderEnabled || isForgottenReminderEnabled }

    private init() {
        self.isForgottenReminderEnabled = UserDefaults.standard.bool(forKey: "wearcost_forgotten_reminder_enabled")
        self.isReminderEnabled = UserDefaults.standard.bool(forKey: "wearcost_reminder_enabled")

        let savedTimestamp = UserDefaults.standard.double(forKey: "wearcost_reminder_time")
        if savedTimestamp > 0 {
            self.reminderTime = Date(timeIntervalSince1970: savedTimestamp)
        } else {
            var components = Calendar.current.dateComponents([.year, .month, .day], from: Date())
            components.hour = 20
            components.minute = 0
            self.reminderTime = Calendar.current.date(from: components) ?? Date()
        }

        checkAuthorizationStatus()
    }

    func checkAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            Task { @MainActor in
                self.isAuthorized = (settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
                self.isDenied = settings.authorizationStatus == .denied
            }
        }
    }

    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            self.isAuthorized = granted
            self.isDenied = !granted
            if granted && self.isReminderEnabled {
                scheduleReminder(at: self.reminderTime)
            }
            return granted
        } catch {
            self.isAuthorized = false
            return false
        }
    }

    func scheduleReminder(at time: Date) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])

        let content = UNMutableNotificationContent()
        content.title = "Log today's outfit"
        content.body = "Record what you wore to bring its cost per wear down."
        content.sound = .default

        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        let request = UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger)
        center.add(request) { error in
            if let error = error {
                print("Failed to schedule notification: \(error.localizedDescription)")
            }
        }
    }

    func cancelReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])
    }

    // MARK: - Forgotten Clothes

    /// Replaces the coming weeks' reminders with ones that match the wardrobe as it is now.
    func refreshForgottenReminders(for items: [WardrobeItem]) {
        let center = UNUserNotificationCenter.current()
        // More slots than are ever scheduled, so reminders from an older version are cleared too.
        center.removePendingNotificationRequests(withIdentifiers: (0..<10).map { "\(forgottenIdentifierPrefix)\($0)" })
        guard isForgottenReminderEnabled else { return }

        let savedDays = UserDefaults.standard.integer(forKey: ForgottenClothes.daysKey)
        let days = savedDays > 0 ? savedDays : ForgottenClothes.defaultDays

        for (index, reminder) in ForgottenClothes.reminders(for: items, days: days).enumerated() {
            guard let item = items.first(where: { $0.id == reminder.garmentID }) else { continue }

            let content = UNMutableNotificationContent()
            content.title = "Remember your \(item.name)?"
            content.body = Self.forgottenBody(for: item, on: reminder.date)
            content.sound = .default

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
            center.add(UNNotificationRequest(
                identifier: "\(forgottenIdentifierPrefix)\(index)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            ))
        }
    }

    static func forgottenBody(for item: WardrobeItem, on date: Date) -> String {
        let days = item.daysUnworn(at: date).counted("day")
        if item.lastWorn == nil {
            return "Bought \(days) ago and still waiting for a first wear."
        }
        let next = CurrencyManager.shared.format(item.nextCostPerWear)
        return "Last worn \(days) ago. One more wear brings it down to \(next)."
    }
}
