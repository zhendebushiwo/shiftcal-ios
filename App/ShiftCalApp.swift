import SwiftUI

@main
struct ShiftCalApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("今天", systemImage: "sun.max.fill") }
            CalendarView()
                .tabItem { Label("月历", systemImage: "calendar") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "slider.horizontal.3") }
        }
        .tint(Color(hex: "3D6BFF"))
    }
}
