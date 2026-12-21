import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @AppStorage("themeID") private var themeID = "graphite"
    @AppStorage("soundOn") private var soundOn = true
    @AppStorage("hapticsOn") private var hapticsOn = true
    @AppStorage("ticksOn") private var ticksOn = true
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("autoRest") private var autoRest = false
    @AppStorage("liveActivityOn") private var liveActivityOn = true
    @State private var notificationsDenied = false
    @State private var confirmClearHistory = false
    @AppStorage("healthOn") private var healthOn = false
    @State private var path: [SettingsRoute] = DemoSeed.settingsPath

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Настройки")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.top, 30)

                    if notificationsDenied {
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "bell.slash.fill").foregroundStyle(theme.stop)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Уведомления выключены").font(.system(size: 15, weight: .semibold))
                                    Text("Без них не будет сигнала об окончании отдыха при заблокированном экране. Нажми, чтобы открыть настройки iOS.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(theme.mut)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card(border: theme.stop)
                        }
                        .buttonStyle(.plain)
                    }

                    SectionTitle("Тема оформления")
                    HStack(spacing: 6) {
                        ForEach(AppTheme.all) { t in
                            Button {
                                withAnimation(.easeInOut(duration: 0.3)) { themeID = t.id }
                            } label: {
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(t.bg)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(t.line, lineWidth: 1)
                                        )
                                        .overlay(alignment: .bottom) {
                                            HStack(spacing: 4) {
                                                Circle().fill(t.acc).frame(width: 13, height: 13)
                                                Circle().fill(t.rest).frame(width: 13, height: 13)
                                            }
                                            .padding(.bottom, 9)
                                        }
                                        .frame(height: 58)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 19, style: .continuous)
                                                .strokeBorder(themeID == t.id ? theme.acc : Color.clear, lineWidth: 3)
                                                .padding(-4)
                                        )
                                    Text(t.name)
                                        .font(.system(size: 11, weight: themeID == t.id ? .bold : .regular))
                                        .foregroundStyle(themeID == t.id ? theme.fg : theme.mut)
                                }
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)

                    SectionTitle("Управление и данные")
                    VStack(spacing: 0) {
                        NavigationLink(value: SettingsRoute.wrist) {
                            navRow("Уведомления на часах", detail: nil)
                        }.buttonStyle(.plain)
                        divider
                        NavigationLink(value: SettingsRoute.myData) {
                            navRow("Мои данные и обмен", detail: nil)
                        }.buttonStyle(.plain)
                    }.card(radius: 16)
                    SectionTitle("Таймер")
                    VStack(spacing: 0) {
                        toggleRow("Звук", $soundOn)
                        divider
                        toggleRow("Вибрация", $hapticsOn)
                        divider
                        toggleRow("Сигналы 3-2-1 в конце отдыха", $ticksOn)
                        divider
                        toggleRow("Не гасить экран на тренировке", $keepAwake)
                        divider
                        toggleRow("Отдых сразу после «Стоп»", $autoRest)
                        divider
                        toggleRow("Таймер на экране блокировки", $liveActivityOn)
                    }
                    .card(radius: 16)

                    SectionTitle("Программа")
                    VStack(spacing: 0) {
                        NavigationLink(value: SettingsRoute.plan) {
                            navRow("Мои тренировки", detail: "\(store.program.days.count) " + Fmt.plural(store.program.days.count, "день", "дня", "дней"))
                        }
                        .buttonStyle(.plain)
                        divider
                        NavigationLink(value: SettingsRoute.library(pickFor: nil)) {
                            navRow("Библиотека упражнений", detail: "\(store.library.exercises.count)")
                        }
                        .buttonStyle(.plain)
                    }
                    .card(radius: 16)

                    SectionTitle("Apple Watch и Здоровье")
                    VStack(alignment: .leading, spacing: 0) {
                        Toggle(isOn: Binding(get: { healthOn }, set: { on in
                            if on { Task { await store.enableHealth() } } else { store.disableHealth() }
                        })) {
                            Text("Пульс и калории с часов").font(.system(size: 15)).foregroundStyle(theme.fg)
                        }
                        .tint(theme.acc)
                        .disabled(!store.healthAvailable)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        divider
                        if store.healthViaShortcut {
                            NavigationLink(value: SettingsRoute.shortcutSetup) {
                                navRow("Настроить команду «\(WorkoutStore.shortcutName)»", detail: nil)
                            }
                            .buttonStyle(.plain)
                            divider
                        }
                        if let error = store.healthError {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(theme.stop)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 14)
                                .padding(.top, 12)
                        }
                        Text(healthHelp)
                            .font(.system(size: 13))
                            .foregroundStyle(theme.mut)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(14)
                    }
                    .card(radius: 16)

                    SectionTitle("Данные")
                    VStack(spacing: 0) {
                        Button { confirmClearHistory = true } label: {
                            navRow("Очистить историю", detail: "\(store.history.count)", color: theme.stop)
                        }
                        .buttonStyle(.plain)
                    }
                    .card(radius: 16)

                    Text("Подход \(appVersion) · иллюстрации силовых упражнений: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.mut)
                        .padding(.horizontal, 4)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .themedTab()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .myData: MyDataView()
                case .wrist: WristSettingsView()
                case .plan: PlanEditorView()
                case .day(let id): DayEditorView(dayID: id)
                case .library(let pickFor): LibraryView(pickFor: pickFor)
                case .shortcutSetup: ShortcutSetupView()
                }
            }
            .alert("Очистить историю?", isPresented: $confirmClearHistory) {
                Button("Очистить", role: .destructive) { store.clearHistory() }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Все сохранённые тренировки будут удалены без возможности восстановления.")
            }
            .task { await refreshNotificationStatus() }
        }
    }

    private var healthHelp: String {
        if !store.healthAvailable { return "«Здоровье» недоступно на этом устройстве." }
        if store.healthViaShortcut {
            return "Бесплатный Apple ID не даёт приложениям прямой доступ к «Здоровью» — это ограничение Apple. Поэтому пульс и калории забирает системное приложение «Команды»: один раз создай команду (около 5 минут). Как пользоваться: в начале тренировки запусти на часах «Тренировка» → «Силовая тренировка», в конце заверши её, затем на экране «Готово!» нажми «Забрать». Пульс и калории всегда можно ввести вручную."
        }
        return "Как пользоваться: в начале тренировки запусти на часах приложение «Тренировка» → «Силовая тренировка», в конце заверши её. Подходы отмечай на iPhone или кнопками уведомлений. После завершения приложение найдёт тренировку часов в «Здоровье» и сохранит в историю пульс, калории и время. Для уведомлений на часах настрой дублирование и заблокируй iPhone."
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private func refreshNotificationStatus() async {
        guard DemoSeed.screen == nil else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsDenied = settings.authorizationStatus == .denied
    }

    private var divider: some View {
        Rectangle().fill(theme.line).frame(height: 1).padding(.leading, 14)
    }

    private func toggleRow(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Text(title).font(.system(size: 15)).foregroundStyle(theme.fg)
        }
        .tint(theme.acc)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func navRow(_ title: String, detail: String?, color: Color? = nil) -> some View {
        HStack {
            Text(title).font(.system(size: 15)).foregroundStyle(color ?? theme.fg)
            Spacer()
            if let detail { Text(detail).font(.system(size: 14)).foregroundStyle(theme.mut) }
            if color == nil { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.mut) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}