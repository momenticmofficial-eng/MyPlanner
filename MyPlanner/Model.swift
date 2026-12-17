import Foundation
import SwiftData
import UserNotifications

/// Повтор задачи
enum RepeatRule: Int, CaseIterable, Identifiable {
    case none = 0, daily, weekly, monthly
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .none: return "Не повторять"
        case .daily: return "Каждый день"
        case .weekly: return "Каждую неделю"
        case .monthly: return "Каждый месяц"
        }
    }
}

@Model
final class TaskItem {
    var title: String
    var note: String
    var due: Date?
    var hasTime: Bool
    var remind: Bool
    var remindOffset: Int      // минут до срока
    var priority: Int          // 0 низкий, 1 обычный, 2 высокий
    var repeatRaw: Int
    var isDone: Bool
    var doneAt: Date?
    var created: Date
    var notificationID: String

    init(title: String, note: String = "", due: Date? = nil, hasTime: Bool = false,
         remind: Bool = false, remindOffset: Int = 0, priority: Int = 1, repeatRule: RepeatRule = .none) {
        self.title = title
        self.note = note
        self.due = due
        self.hasTime = hasTime
        self.remind = remind
        self.remindOffset = remindOffset
        self.priority = priority
        self.repeatRaw = repeatRule.rawValue
        self.isDone = false
        self.doneAt = nil
        self.created = .now
        self.notificationID = UUID().uuidString
    }

    var repeatRule: RepeatRule {
        get { RepeatRule(rawValue: repeatRaw) ?? .none }
        set { repeatRaw = newValue.rawValue }
    }

    var isOverdue: Bool {
        guard !isDone, let due else { return false }
        if hasTime { return due < .now }
        return due < Calendar.current.startOfDay(for: .now)
    }

    /// Отметить выполненной. Повторяющаяся задача переезжает на следующий срок.
    func toggleDone() {
        if !isDone, repeatRule != .none, let d = due {
            due = TaskItem.nextDate(after: d, rule: repeatRule)
        } else {
            isDone.toggle()
            doneAt = isDone ? .now : nil
        }
        Notifier.schedule(self)
    }

    static func nextDate(after date: Date, rule: RepeatRule) -> Date {
        let cal = Calendar.current
        var next = date
        let today = cal.startOfDay(for: .now)
        repeat {
            switch rule {
            case .none: return date
            case .daily: next = cal.date(byAdding: .day, value: 1, to: next) ?? next
            case .weekly: next = cal.date(byAdding: .weekOfYear, value: 1, to: next) ?? next
            case .monthly: next = cal.date(byAdding: .month, value: 1, to: next) ?? next
            }
        } while next < today
        return next
    }

    var dueText: String? {
        guard let due else { return nil }
        let cal = Calendar.current
        var s: String
        if cal.isDateInToday(due) { s = "Сегодня" }
        else if cal.isDateInTomorrow(due) { s = "Завтра" }
        else if cal.isDateInYesterday(due) { s = "Вчера" }
        else { s = due.formatted(.dateTime.day().month(.wide)) }
        if hasTime { s += ", " + due.formatted(date: .omitted, time: .shortened) }
        return s
    }
}

/// Локальные уведомления
enum Notifier {
    static func requestAccess() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func cancel(_ t: TaskItem) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [t.notificationID])
    }

    static func schedule(_ t: TaskItem) {
        cancel(t)
        guard t.remind, !t.isDone, let due = t.due else { return }
        let cal = Calendar.current
        var fire = due
        if !t.hasTime { fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: due) ?? due }
        fire = fire.addingTimeInterval(TimeInterval(-t.remindOffset * 60))

        let content = UNMutableNotificationContent()
        content.title = t.title
        content.body = t.note.isEmpty ? (t.dueText ?? "Напоминание") : t.note
        content.sound = .default

        let parts: Set<Calendar.Component>
        let repeats: Bool
        switch t.repeatRule {
        case .daily: parts = [.hour, .minute]; repeats = true
        case .weekly: parts = [.weekday, .hour, .minute]; repeats = true
        case .monthly: parts = [.day, .hour, .minute]; repeats = true
        case .none:
            guard fire > .now else { return }
            parts = [.year, .month, .day, .hour, .minute]; repeats = false
        }
        let trigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents(parts, from: fire), repeats: repeats)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: t.notificationID, content: content, trigger: trigger))
    }
}
