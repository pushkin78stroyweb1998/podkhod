import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct PodkhodWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let theme = AppTheme.byID(context.state.palette ?? context.attributes.themeID)
            let isRest = context.state.phase == "rest"
            let color = theme.isDark ? (isRest ? theme.rest : theme.acc) : (isRest ? Color.orange : Color.white)
            let icon = isRest ? "timer" : "dumbbell.fill"
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(isRest ? "Отдых" : "Подход", systemImage: icon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityTimerText(state: context.state)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(color)
                        .frame(maxWidth: 96)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exercise).font(.headline).lineLimit(1)
                        Text(context.state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: icon).foregroundStyle(color)
            } compactTrailing: {
                ActivityTimerText(state: context.state)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color)
                    .frame(width: 46)
            } minimal: {
                Image(systemName: icon).foregroundStyle(color)
            }
        }
    }
}

struct ActivityTimerText: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if state.phase == "rest", let end = state.end, end > state.start {
            Text(timerInterval: state.start...end, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else if state.phase == "work" {
            Text(state.start, style: .timer)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else {
            Text("—")
        }
    }
}

struct LockScreenActivityView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let theme = AppTheme.byID(context.state.palette ?? context.attributes.themeID)
        let isRest = context.state.phase == "rest"
        let color = theme.isDark ? (isRest ? theme.rest : theme.acc) : (isRest ? Color.orange : Color.white)
        let state = context.state
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "dumbbell.fill").foregroundStyle(color)
                Text("Подход").bold()
                Text("· " + status).foregroundStyle(.white.opacity(0.82))
                Spacer(minLength: 2)
                Text("\(state.day ?? context.attributes.dayTitle) · \(Int(state.progress * 100))%")
                    .foregroundStyle(.white.opacity(0.74))
            }.font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.78)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.exercise).font(.system(size: 16, weight: .bold)).lineLimit(1)
                    Text(state.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                if isRest || state.phase == "work" {
                    ActivityTimerText(state: state).font(.system(size: 29, weight: .heavy))
                        .foregroundStyle(color).frame(width: 92, alignment: .trailing).minimumScaleFactor(0.65)
                }
            }
            if isRest, let end = state.end, end > state.start {
                ProgressView(timerInterval: state.start...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: { EmptyView() }.tint(color).frame(height: 4)
            }
            if let actions = state.actions, let screen = state.screen, let rev = state.revision {
                HStack(spacing: 6) {
                    ForEach(actions, id: \.self) { action in
                        control(action, primary: action == actions.first, screen: screen, revision: rev, theme: theme)
                    }
                }.padding(.top, 2)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10).foregroundStyle(.white)
    }

    private var status: String {
        switch context.state.screen {
        case "paused": return "Пауза"
        case "working": return context.state.cardio == true ? "Кардио" : "В работе"
        case "rest": return "Отдых"
        case "complete": return "Готово"
        case "confirm": return "Завершить?"
        case "stopped": return "Записано"
        default: return "К старту"
        }
    }

    private func title(_ key: String) -> String {
        switch key {
        case "start": return context.state.cardio == true ? "Старт кардио" : "Старт подхода"
        case "stopRest": return "Стоп и отдых"
        case "stop": return "Стоп"
        case "rest": return "Начать отдых"
        case "skipRest": return "Закончить отдых"
        case "extend": return "+15 с"
        case "more": return "+30 с"
        case "pause": return "Пауза"
        case "resume": return "Продолжить"
        case "finish": return "Завершить…"
        case "back": return "Назад"
        case "confirm": return "Сохранить и выйти"
        default: return "—"
        }
    }

    private func control(_ key: String, primary: Bool, screen: String, revision: UUID, theme: AppTheme) -> some View {
        let small = key == "pause" || key == "extend" || key == "more"
        let fill = key == "stopRest" ? Color(red: 1, green: 0.39, blue: 0.37) : theme.acc
        let ink = key == "stopRest" ? Color.black : theme.onAcc
        return Button(intent: WorkoutCardIntent(command: key, screen: screen, revision: revision)) {
            Group {
                if key == "pause" { Image(systemName: "pause.fill") }
                else { Text(title(key)).lineLimit(1).minimumScaleFactor(0.72) }
            }
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 4).frame(maxWidth: small ? 52 : .infinity, minHeight: 44)
            .foregroundStyle(primary ? ink : Color.white)
            .background(primary ? fill : Color.white.opacity(0.17), in: Capsule())
            .contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityLabel(title(key))
    }
}
