import SwiftUI
import UIKit
@preconcurrency import UserNotifications

/// The daily local notification. Only a week of one-off reminders is ever queued, so they
/// stop on their own if the app isn't opened again.
@MainActor
@Observable
final class StreakReminder {
    static let shared = StreakReminder()

    private static let onKey = "detour.streak.reminder.on"
    private static let hourKey = "detour.streak.reminder.hour"
    private static let minuteKey = "detour.streak.reminder.minute"
    nonisolated static let daysAhead = 7
    private static let ids = (0..<daysAhead).map { "detour.streak.\($0)" }
    private static let lines = [
        "Fifteen minutes outside?",
        "I spotted a good day for a detour.",
        "Show me something on this planet?",
        "Shoes on? I'm ready when you are.",
        "A little wander sounds nice.",
        "What's around the corner today?",
        "Take me somewhere small.",
    ]

    private(set) var isOn: Bool
    /// iOS is not letting the app notify.
    private(set) var denied = false
    var hour: Int { didSet { defaults.set(hour, forKey: Self.hourKey) } }
    var minute: Int { didSet { defaults.set(minute, forKey: Self.minuteKey) } }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isOn = defaults.bool(forKey: Self.onKey)
        hour = defaults.object(forKey: Self.hourKey) as? Int ?? 17
        minute = defaults.object(forKey: Self.minuteKey) as? Int ?? 0
    }

    var time: Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now
    }

    func setTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        hour = parts.hour ?? hour
        minute = parts.minute ?? minute
    }

    /// Returns whether reminders ended up on. Call `sync` afterwards to queue them.
    func setOn(_ on: Bool) async -> Bool {
        guard on else {
            clear()
            return false
        }
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        denied = !granted
        store(granted)
        return granted
    }

    /// Notices permission being taken away, or given back, in iOS Settings.
    func refreshPermission() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        denied = status == .denied
        if isOn && (status == .denied || status == .notDetermined) { clear() }
    }

    func sync(doneToday: Bool, alienName: String) async {
        await refreshPermission()
        guard isOn else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: Self.ids)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let dates = Self.dates(now: .now, hour: hour, minute: minute, doneToday: doneToday, calendar: calendar)
        for (id, date) in zip(Self.ids, dates) {
            let content = UNMutableNotificationContent()
            content.title = alienName
            content.body = Self.lines[(calendar.ordinality(of: .day, in: .era, for: date) ?? 0) % Self.lines.count]
            content.sound = .default
            var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            parts.calendar = calendar
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger), withCompletionHandler: nil)
        }
    }

    func clear() {
        store(false)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: Self.ids)
    }

    /// When to remind: today and the six days after, minus today if it is done or the time has gone.
    nonisolated static func dates(now: Date, hour: Int, minute: Int, doneToday: Bool, calendar: Calendar) -> [Date] {
        let start = calendar.startOfDay(for: now)
        return (0..<daysAhead).compactMap { offset in
            guard !(offset == 0 && doneToday),
                  let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  date > now else { return nil }
            return date
        }
    }

    private func store(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.onKey)
    }
}

struct StreakReminderCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var reminder = StreakReminder.shared
    /// Keeps the switch on while iOS is asking.
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { reminder.isOn || asking }, set: { on in Task { await turn(on) } })) {
                HStack(spacing: 12) {
                    ProfileIcon(symbol: "bell.fill", fill: Theme.sun)
                    Text("Daily reminder")
                        .font(Theme.body(.body).weight(.semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .tint(Theme.plum)
            .frame(minHeight: Theme.target)
            .accessibilityIdentifier("streak-reminder")

            if reminder.isOn {
                DatePicker(selection: Binding(get: { reminder.time }, set: { date in
                    reminder.setTime(date)
                    Task { await sync() }
                }), displayedComponents: .hourAndMinute) {
                    Text("Time")
                        .font(Theme.body())
                        .foregroundStyle(Theme.ink)
                }
                .frame(minHeight: Theme.target)
            }

            if reminder.denied {
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .paperCard(padding: 0)
        .task(id: scenePhase) { await reminder.refreshPermission() }
    }

    private func turn(_ on: Bool) async {
        asking = on
        _ = await reminder.setOn(on)
        asking = false
        await sync()
    }

    private func sync() async {
        await reminder.sync(doneToday: app.stats.streak?.doneToday ?? false,
                            alienName: app.companion?.displayName ?? "Your alien")
    }
}
