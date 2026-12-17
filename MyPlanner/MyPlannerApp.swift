import SwiftUI
import SwiftData

@main
struct MyPlannerApp: App {
    @StateObject private var calendar = CalendarService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(calendar)
        }
        .modelContainer(for: TaskItem.self)
    }
}

struct RootView: View {
    @EnvironmentObject private var calendar: CalendarService

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Сегодня", systemImage: "sun.max") }
            CalendarTab()
                .tabItem { Label("Календарь", systemImage: "calendar") }
            AllTasksView()
                .tabItem { Label("Все задачи", systemImage: "checklist") }
        }
        .task {
            await Notifier.requestAccess()
            await calendar.request()
        }
    }
}
