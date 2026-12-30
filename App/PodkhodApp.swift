import SwiftUI
import UserNotifications

@main
@MainActor
struct PodkhodApp: App {
    @State private var store: WorkoutStore

    init() {
        let value = DemoSeed.storeIfRequested() ?? WorkoutRuntime.shared
        _store = State(initialValue: value)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
        }
    }
}

@MainActor enum WorkoutRuntime {
    static let shared: WorkoutStore = {
        let store = WorkoutStore.live()
        NotificationDelegate.shared.connect(store)
        return store
    }()
}

struct RootView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("themeID") private var themeID = "neon"
    @State private var tab = DemoSeed.initialTab
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        let theme = AppTheme.byID(themeID)
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Тренировки", systemImage: "dumbbell.fill") }
                .tag(0)
            ExercisesTab()
                .tabItem { Label("Упражнения", systemImage: "figure.strengthtraining.traditional") }
                .tag(1)
            HistoryView()
                .tabItem { Label("История", systemImage: "list.bullet.rectangle.portrait") }
                .tag(2)
            TrendsView()
                .tabItem { Label("Прогресс", systemImage: "chart.xyaxis.line") }
                .tag(4)
            SettingsView()
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
                .tag(3)
        }
        .tint(theme.acc)
        .environment(\.theme, theme)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .safeAreaInset(edge: .top) {
            if let message = store.storageWarning { Text(message).font(.footnote).padding(10).background(.red).foregroundStyle(.white) }
        }
        .onChange(of: themeID) { _, _ in store.resyncActivity() }
        .onReceive(ticker) { _ in store.tick() }
        .onOpenURL { url in _ = store.handleURL(url) }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.tick()
                store.resyncActivity()
                Task { await store.refreshPendingHealth() }
            }
        }
    }
}

/// Общий фон вкладки и непрозрачная панель вкладок в цветах темы.
struct ThemedTab: ViewModifier {
    @Environment(\.theme) private var theme
    func body(content: Content) -> some View {
        content
            .foregroundStyle(theme.fg)
            .background(theme.bg.ignoresSafeArea())
            .toolbarBackground(theme.s1, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
    }
}

extension View {
    func themedTab() -> some View { modifier(ThemedTab()) }
}