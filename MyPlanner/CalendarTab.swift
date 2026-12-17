import SwiftUI
import SwiftData

struct CalendarTab: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var calendar: CalendarService
    @Query(sort: \TaskItem.created) private var all: [TaskItem]

    @State private var month = Calendar.current.startOfDay(for: .now)
    @State private var selected = Calendar.current.startOfDay(for: .now)
    @State private var editing: EditTarget?

    private let cal = Calendar.current

    private var weekdaySymbols: [String] {
        let s = cal.shortStandaloneWeekdaySymbols
        let f = cal.firstWeekday - 1
        return Array(s[f...] + s[..<f])
    }

    /// Ячейки месяца: nil = пустая клетка перед первым числом
    private var days: [Date?] {
        guard let interval = cal.dateInterval(of: .month, for: month),
              let count = cal.range(of: .day, in: .month, for: month)?.count else { return [] }
        let first = interval.start
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        var res: [Date?] = Array(repeating: nil, count: lead)
        for i in 0..<count { res.append(cal.date(byAdding: .day, value: i, to: first)) }
        return res
    }

    private var taskDays: [Date: (open: Int, done: Int)] {
        var m: [Date: (open: Int, done: Int)] = [:]
        for t in all {
            guard let d = t.due else { continue }
            let k = cal.startOfDay(for: d)
            var v = m[k] ?? (0, 0)
            if t.isDone { v.done += 1 } else { v.open += 1 }
            m[k] = v
        }
        return m
    }

    private var dayTasks: [TaskItem] {
        all.filter { t in t.due.map { cal.isDate($0, inSameDayAs: selected) } ?? false }
            .sorted { ($0.isDone ? 1 : 0, $0.due!) < ($1.isDone ? 1 : 0, $1.due!) }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                List {
                    Section { monthGrid }
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))

                    let events = calendar.events(on: selected)
                    if !events.isEmpty {
                        Section("События") { ForEach(events, id: \.eventIdentifier) { EventRow(event: $0) } }
                    }
                    Section(selected.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized) {
                        if dayTasks.isEmpty { Text("Задач нет").foregroundStyle(.secondary) }
                        ForEach(dayTasks) { t in
                            TaskRow(task: t) { editing = EditTarget(task: t) }
                        }
                        .onDelete { idx in
                            let items = dayTasks
                            for i in idx { Notifier.cancel(items[i]); context.delete(items[i]) }
                        }
                    }
                }
                .id(calendar.version)
                AddButton { editing = EditTarget(task: nil, date: selected) }
            }
            .navigationTitle("Календарь")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Сегодня") {
                        withAnimation {
                            selected = cal.startOfDay(for: .now)
                            month = selected
                        }
                    }
                }
            }
            .sheet(item: $editing) { TaskEditor(task: $0.task, defaultDate: $0.date) }
        }
    }

    private var monthGrid: some View {
        let eventDays = calendar.eventDays(in: month)
        let marks = taskDays
        return VStack(spacing: 10) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year()).capitalized)
                    .font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 8)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(weekdaySymbols, id: \.self) { s in
                    Text(s).font(.caption2).foregroundStyle(.secondary)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, mark: marks[day], hasEvent: eventDays.contains(day))
                    } else {
                        Color.clear.frame(height: 40)
                    }
                }
            }
        }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -50 { shift(1) } else if v.translation.width > 50 { shift(-1) }
        })
    }

    private func dayCell(_ day: Date, mark: (open: Int, done: Int)?, hasEvent: Bool) -> some View {
        let isSel = cal.isDate(day, inSameDayAs: selected)
        let isToday = cal.isDateInToday(day)
        return VStack(spacing: 3) {
            Text("\(cal.component(.day, from: day))")
                .font(.callout.weight(isToday ? .bold : .regular))
                .foregroundStyle(isSel ? .white : (isToday ? Color.accentColor : .primary))
                .frame(width: 32, height: 32)
                .background(Circle().fill(isSel ? Color.accentColor : .clear))
            HStack(spacing: 3) {
                if let m = mark, m.open > 0 { Circle().fill(Color.accentColor).frame(width: 5, height: 5) }
                else if mark != nil { Circle().fill(Color.secondary.opacity(0.5)).frame(width: 5, height: 5) }
                if hasEvent { Circle().fill(Color.orange).frame(width: 5, height: 5) }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { selected = day } }
    }

    private func shift(_ n: Int) {
        withAnimation {
            if let m = cal.date(byAdding: .month, value: n, to: month) { month = m }
        }
    }
}
