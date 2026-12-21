import ActivityKit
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
            let theme = AppTheme.byID(context.attributes.themeID)
            let isRest = context.state.phase == "rest"
            let color = isRest ? theme.rest : theme.acc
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
        let theme = AppTheme.byID(context.attributes.themeID)
        let isRest = context.state.phase == "rest"
        let color = isRest ? theme.rest : theme.acc
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "dumbbell.fill").foregroundStyle(theme.acc)
                Text("Подход").font(.subheadline.weight(.bold))
                Spacer()
                Text("\(context.attributes.dayTitle) · \(Int(context.state.progress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.phase == "paused" ? "Пауза" : isRest ? "Отдых" : (context.state.phase == "work" ? "Идёт подход" : "Готов к подходу"))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    Text(context.state.exercise).font(.headline).lineLimit(1)
                    Text(context.state.detail).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
                Spacer()
                ActivityTimerText(state: context.state)
                    .font(.system(size: 38, weight: .heavy))
                    .foregroundStyle(color)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
            if isRest, let end = context.state.end, end > context.state.start {
                ProgressView(timerInterval: context.state.start...end, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(color)
            }
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}