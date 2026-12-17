import Foundation
import EventKit
import SwiftUI

/// События из календаря iPhone (только чтение)
@MainActor
final class CalendarService: ObservableObject {
    private let store = EKEventStore()
    @Published var granted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    @Published var version = 0

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.version += 1 }
        }
    }

    func request() async {
        if granted { return }
        let ok = (try? await store.requestFullAccessToEvents()) ?? false
        granted = ok
        version += 1
    }

    func events(on day: Date) -> [EKEvent] {
        guard granted else { return [] }
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return [] }
        let p = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: p).sorted { $0.startDate < $1.startDate }
    }

    /// Дни месяца, в которых есть события
    func eventDays(in month: Date) -> Set<Date> {
        guard granted else { return [] }
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .month, for: month) else { return [] }
        let p = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        var days = Set<Date>()
        for e in store.events(matching: p) {
            var d = cal.startOfDay(for: e.startDate)
            let last = cal.startOfDay(for: max(e.startDate, e.endDate.addingTimeInterval(-1)))
            while d <= last {
                days.insert(d)
                guard let n = cal.date(byAdding: .day, value: 1, to: d) else { break }
                d = n
            }
        }
        return days
    }
}

struct EventRow: View {
    let event: EKEvent
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(cgColor: event.calendar.cgColor))
                .frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title ?? "Событие")
                Text(event.isAllDay ? "Весь день" :
                        "\(event.startDate.formatted(date: .omitted, time: .shortened)) – \(event.endDate.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
