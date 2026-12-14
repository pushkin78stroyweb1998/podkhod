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
    @State private var confirmResetProgram = false

    var body: some View {
        NavigationStack {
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
                        ForEach(store.program.days) { d in
                            NavigationLink(value: d.id) {
                                navRow("Изменить «\(d.title)»", detail: "\(d.exercises.count) упр.")
                            }
                            .buttonStyle(.plain)
                            divider
                        }
                        Button { confirmResetProgram = true } label: {
                            navRow("Вернуть программу по умолчанию", detail: nil, color: theme.stop)
                        }
                        .buttonStyle(.plain)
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

                    Text("Подход \(appVersion) · иллюстрации упражнений: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)")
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
            .navigationDestination(for: String.self) { dayID in
                ProgramEditView(dayID: dayID)
            }
            .alert("Очистить историю?", isPresented: $confirmClearHistory) {
                Button("Очистить", role: .destructive) { store.clearHistory() }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Все сохранённые тренировки будут удалены без возможности восстановления.")
            }
            .alert("Вернуть программу по умолчанию?", isPresented: $confirmResetProgram) {
                Button("Вернуть", role: .destructive) { store.resetProgram() }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Подходы, повторы и отдых всех упражнений вернутся к исходным значениям.")
            }
            .task { await refreshNotificationStatus() }
        }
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

struct ProgramEditView: View {
    let dayID: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let day = store.day(dayID)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(day.subtitle).font(.system(size: 14)).foregroundStyle(theme.mut).padding(.horizontal, 4)
                ForEach(day.exercises) { ex in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            NumBadge(text: ex.id, active: false)
                            Text(ex.name).font(.system(size: 15, weight: .semibold))
                        }
                        Stepper(value: Binding(get: { ex.sets }, set: { store.setOverride(ex.id, sets: $0) }), in: 1...10) {
                            Text("Подходы: \(ex.sets)").font(.system(size: 15))
                        }
                        Stepper(value: Binding(get: { ex.rest }, set: { store.setOverride(ex.id, rest: $0) }), in: 15...600, step: 15) {
                            Text("Отдых: \(Fmt.clock(Double(ex.rest)))").font(.system(size: 15))
                        }
                        HStack {
                            Text("Повторы").font(.system(size: 15))
                            Spacer()
                            TextField("8–12", text: Binding(get: { ex.reps }, set: { store.setOverride(ex.id, reps: $0) }))
                                .multilineTextAlignment(.trailing)
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 90)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(theme.s2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        }
                    }
                    .padding(14)
                    .card()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .foregroundStyle(theme.fg)
        .tint(theme.acc)
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(day.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
    }
}
