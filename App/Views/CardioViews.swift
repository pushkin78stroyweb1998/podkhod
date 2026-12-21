import SwiftUI

struct CardioRow: View {
    let kind: CardioKind
    let index: Int
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let log = store.log(kind.rawValue, index)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Интервал \(index + 1)", systemImage: log.done ? "checkmark.circle.fill" : "timer")
                    .foregroundStyle(theme.acc)
                Spacer()
                if let elapsed = log.duration { Text(Fmt.clock(elapsed)).monospacedDigit() }
            }.font(.subheadline.bold())
            HStack(spacing: 10) {
                field("Уровень нагрузки", \.level, steps: false)
                field(kind.usesSteps ? "Шаги" : "Дистанция, км", \.amount, steps: kind.usesSteps)
            }
            Text("Показания с тренажёра можно внести вручную. Время запишется при нажатии «Стоп».")
                .font(.caption).foregroundStyle(theme.mut)
        }.padding(8)
    }

    private func field(_ title: String, _ path: WritableKeyPath<CardioMetrics, String>, steps: Bool) -> some View {
        let binding = Binding<String>(get: {
            store.log(kind.rawValue, index).cardio?[keyPath: path] ?? ""
        }, set: { value in
            var metrics = store.log(kind.rawValue, index).cardio ?? CardioMetrics()
            metrics[keyPath: path] = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if metrics.valid(for: kind) { store.updateLog(kind.rawValue, index) { $0.cardio = metrics } }
        })
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(theme.mut)
            TextField("—", text: binding)
                .keyboardType(steps ? .numberPad : .decimalPad).monospacedDigit()
                .padding(10).background(theme.s2, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel(Text(title))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The same 24 frame sheet drives both the workout and the technique card.
struct CardioArt: View {
    let name: String
    let size: CGFloat
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var frozen: Int?
    @State private var origin = Date()

    var body: some View {
        if !reduceMotion, let sheet = ArtCache.image(name + "_motion") {
            let rate = name == CardioKind.rower.rawValue ? 8.0 : 16.0
            TimelineView(.animation(minimumInterval: 1.0 / rate, paused: frozen != nil || phase != .active)) { clock in
                let n = frozen ?? (Int(max(0, clock.date.timeIntervalSince(origin)) * rate) % 24)
                ZStack(alignment: .bottomTrailing) {
                    Image(uiImage: sheet).resizable()
                        .frame(width: size * 6, height: size * 4)
                        .offset(x: -size * CGFloat(n % 6), y: -size * CGFloat(n / 6))
                        .frame(width: size, height: size, alignment: .topLeading).clipped()
                        .modifier(CardioInk(dark: theme.isDark))
                        .transaction { $0.animation = nil }
                        .accessibilityHidden(true)
                        .frame(maxWidth: .infinity)
                    Button {
                        if let held = frozen {
                            origin = Date().addingTimeInterval(-Double(held) / rate)
                            frozen = nil
                        } else { frozen = n }
                    } label: {
                        Image(systemName: frozen == nil ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title2).foregroundStyle(theme.acc).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel(frozen == nil ? "Приостановить показ" : "Продолжить показ")
                }
            }
        } else {
            ArtImage(name: name + "_1")
            ArtImage(name: name + "_2")
        }
    }
}

private struct CardioInk: ViewModifier {
    let dark: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if dark { content.colorInvert().blendMode(.screen).opacity(0.92) }
        else { content.blendMode(.multiply) }
    }
}
