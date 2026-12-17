import SwiftUI
import SwiftData

// MARK: - Строка задачи

struct TaskRow: View {
    @Bindable var task: TaskItem
    var onOpen: () -> Void

    private var flagColor: Color {
        switch task.priority {
        case 2: return .red
        case 0: return .gray
        default: return .clear
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation { task.toggleDone() }
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(task.isDone ? Color.accentColor : .secondary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                HStack(spacing: 6) {
                    if let d = task.dueText {
                        Label(d, systemImage: task.hasTime ? "clock" : "calendar")
                            .foregroundStyle(task.isOverdue ? .red : .secondary)
                    }
                    if task.repeatRule != .none { Image(systemName: "repeat") }
                    if task.remind { Image(systemName: "bell") }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if task.priority != 1 {
                Image(systemName: "flag.fill").foregroundStyle(flagColor).font(.caption)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
    }
}

// MARK: - Редактор

struct TaskEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let task: TaskItem?

    @State private var title = ""
    @State private var note = ""
    @State private var hasDue = false
    @State private var due = Date()
    @State private var hasTime = false
    @State private var remind = false
    @State private var offset = 0
    @State private var priority = 1
    @State private var rule: RepeatRule = .none
    @FocusState private var titleFocused: Bool

    init(task: TaskItem?, defaultDate: Date? = nil) {
        self.task = task
        if let t = task {
            _title = State(initialValue: t.title)
            _note = State(initialValue: t.note)
            _hasDue = State(initialValue: t.due != nil)
            _due = State(initialValue: t.due ?? Date())
            _hasTime = State(initialValue: t.hasTime)
            _remind = State(initialValue: t.remind)
            _offset = State(initialValue: t.remindOffset)
            _priority = State(initialValue: t.priority)
            _rule = State(initialValue: t.repeatRule)
        } else if let d = defaultDate {
            _hasDue = State(initialValue: true)
            _due = State(initialValue: d)
        }
    }

    private let offsets: [(Int, String)] = [(0, "В момент срока"), (5, "За 5 минут"), (15, "За 15 минут"),
                                            (30, "За 30 минут"), (60, "За 1 час"), (1440, "За 1 день")]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Что сделать", text: $title)
                        .focused($titleFocused)
                    TextField("Заметка", text: $note, axis: .vertical)
                        .lineLimit(1...5)
                }
                Section {
                    Toggle("Срок", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Дата", selection: $due, displayedComponents: .date)
                        Toggle("Время", isOn: $hasTime.animation())
                        if hasTime {
                            DatePicker("Время", selection: $due, displayedComponents: .hourAndMinute)
                        }
                        Picker("Повтор", selection: $rule) {
                            ForEach(RepeatRule.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
                if hasDue {
                    Section(footer: Text(hasTime ? "" : "Без времени напомню в 9:00.")) {
                        Toggle("Напомнить", isOn: $remind.animation())
                        if remind {
                            Picker("Когда", selection: $offset) {
                                ForEach(offsets, id: \.0) { Text($0.1).tag($0.0) }
                            }
                        }
                    }
                }
                Section {
                    Picker("Важность", selection: $priority) {
                        Text("Низкая").tag(0)
                        Text("Обычная").tag(1)
                        Text("Высокая").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                if let task {
                    Section {
                        Button("Удалить задачу", role: .destructive) {
                            Notifier.cancel(task)
                            context.delete(task)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(task == nil ? "Новая задача" : "Задача")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово", action: save)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { if task == nil { titleFocused = true } }
        }
    }

    private func save() {
        let t = task ?? TaskItem(title: "")
        t.title = title.trimmingCharacters(in: .whitespaces)
        t.note = note
        t.due = hasDue ? (hasTime ? due : Calendar.current.startOfDay(for: due)) : nil
        t.hasTime = hasDue && hasTime
        t.remind = hasDue && remind
        t.remindOffset = offset
        t.priority = priority
        t.repeatRule = hasDue ? rule : .none
        if task == nil { context.insert(t) }
        Notifier.schedule(t)
        dismiss()
    }
}

// MARK: - Общие кусочки

struct EditTarget: Identifiable {
    let id = UUID()
    let task: TaskItem?
    var date: Date? = nil
}

struct AddButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(Circle().fill(Color.accentColor))
                .shadow(radius: 6, y: 3)
        }
        .padding(20)
    }
}

// MARK: - Сегодня

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var calendar: CalendarService
    @Query(sort: \TaskItem.created) private var all: [TaskItem]
    @State private var editing: EditTarget?

    private var overdue: [TaskItem] { all.filter { $0.isOverdue && !Calendar.current.isDateInToday($0.due!) } }
    private var today: [TaskItem] {
        all.filter { t in
            guard let d = t.due else { return false }
            return Calendar.current.isDateInToday(d) && (!t.isDone || Calendar.current.isDateInToday(t.doneAt ?? .distantPast))
        }
        .sorted { ($0.isDone ? 1 : 0, $0.due!) < ($1.isDone ? 1 : 0, $1.due!) }
    }
    private var inbox: [TaskItem] { all.filter { $0.due == nil && !$0.isDone } }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                List {
                    let events = calendar.events(on: .now)
                    if !events.isEmpty {
                        Section("В календаре") { ForEach(events, id: \.eventIdentifier) { EventRow(event: $0) } }
                    }
                    if !overdue.isEmpty {
                        Section("Просрочено") { rows(overdue) }
                    }
                    Section("Сегодня") {
                        if today.isEmpty { Text("На сегодня задач нет").foregroundStyle(.secondary) }
                        rows(today)
                    }
                    if !inbox.isEmpty {
                        Section("Без срока") { rows(inbox) }
                    }
                }
                .id(calendar.version)
                AddButton { editing = EditTarget(task: nil, date: .now) }
            }
            .navigationTitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).capitalized)
            .sheet(item: $editing) { TaskEditor(task: $0.task, defaultDate: $0.date) }
        }
    }

    @ViewBuilder private func rows(_ items: [TaskItem]) -> some View {
        ForEach(items) { t in
            TaskRow(task: t) { editing = EditTarget(task: t) }
        }
        .onDelete { idx in
            for i in idx { Notifier.cancel(items[i]); context.delete(items[i]) }
        }
    }
}

// MARK: - Все задачи

struct AllTasksView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TaskItem.created) private var all: [TaskItem]
    @State private var editing: EditTarget?
    @State private var showDone = false

    private var active: [TaskItem] {
        all.filter { !$0.isDone }.sorted {
            switch ($0.due, $1.due) {
            case let (a?, b?): return a < b
            case (nil, _?): return false
            case (_?, nil): return true
            default: return $0.created > $1.created
            }
        }
    }
    private var done: [TaskItem] { all.filter { $0.isDone }.sorted { ($0.doneAt ?? .distantPast) > ($1.doneAt ?? .distantPast) } }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                List {
                    Section("Активные · \(active.count)") {
                        if active.isEmpty { Text("Всё сделано 🎉").foregroundStyle(.secondary) }
                        rows(active)
                    }
                    if !done.isEmpty {
                        Section {
                            DisclosureGroup("Выполненные · \(done.count)", isExpanded: $showDone) { rows(done) }
                        }
                    }
                }
                AddButton { editing = EditTarget(task: nil) }
            }
            .navigationTitle("Все задачи")
            .sheet(item: $editing) { TaskEditor(task: $0.task, defaultDate: $0.date) }
        }
    }

    @ViewBuilder private func rows(_ items: [TaskItem]) -> some View {
        ForEach(items) { t in
            TaskRow(task: t) { editing = EditTarget(task: t) }
        }
        .onDelete { idx in
            for i in idx { Notifier.cancel(items[i]); context.delete(items[i]) }
        }
    }
}
