import SwiftUI

struct AppearanceMenu: View {
    let styleID: String
    @Binding var themeID: String
    @Environment(\.theme) private var theme

    var body: some View {
        ForEach(WorkoutStyle.allCases) { style in
            let selected = styleID == style.id
            let sample = AppTheme.byID(style.palette)
            Button { style.activate(in: .standard) } label: {
                HStack(spacing: 12) {
                    Image(systemName: style == .volt ? "dumbbell.fill" : style == .focus ? "plusminus" : "chart.xyaxis.line")
                        .foregroundStyle(sample.acc).frame(width: 44, height: 44).background(sample.bg, in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(style.title).font(.headline).foregroundStyle(theme.fg)
                        Text(style.detail).font(.subheadline).foregroundStyle(theme.mut).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.acc) }
                }
                .multilineTextAlignment(.leading).padding(12)
                .card(radius: 24, border: selected ? theme.acc : theme.line, lineWidth: selected ? 2 : 1)
            }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
        }
        SectionTitle("Палитра · " + theme.name)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 5)], spacing: 14) {
            ForEach(AppTheme.all) { t in
                let selected = themeID == t.id
                Button { themeID = t.id } label: {
                    VStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Circle().fill(t.acc).frame(width: 13, height: 13)
                            Circle().fill(t.rest).frame(width: 13, height: 13)
                        }.frame(width: 52, height: 48).background(t.bg, in: Capsule())
                        .overlay(Capsule().strokeBorder(selected ? theme.acc : t.line, lineWidth: selected ? 3 : 1))
                        .overlay(alignment: .topTrailing) {
                            if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.onAcc, theme.acc).offset(x: 4, y: -3) }
                        }
                        Text(t.name).font(.caption).foregroundStyle(theme.fg).minimumScaleFactor(0.75)
                    }
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(.vertical, 6)
    }
}

struct JournalWeek: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    private let names = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
    var body: some View {
        let calendar = Calendar.current
        let now = store.now()
        let start = (calendar.component(.weekday, from: now) + 5) % 7
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                let day = calendar.date(byAdding: .day, value: i - start, to: now) ?? now
                let logged = store.history.contains { calendar.isDate($0.date, inSameDayAs: day) }
                VStack(spacing: 5) {
                    Text(names[i]).font(.caption)
                    Text(String(calendar.component(.day, from: day))).font(.headline)
                    Circle().frame(width: 5, height: 5).opacity(logged ? 1 : 0)
                }.frame(maxWidth: .infinity).padding(.vertical, 8)
                .background(i == start ? theme.acc : Color.clear, in: Capsule())
                .foregroundStyle(i == start ? theme.onAcc : theme.fg)
                .accessibilityLabel(Fmt.date(day, "EEEE, d MMMM") + (logged ? ", была тренировка" : ""))
            }
        }
    }
}

struct JournalTrend: View {
    let day: TrainingDay
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    private var series: (name: String, values: [Double]) {
        var best: (String, [Double]) = ("", [])
        for ex in day.exercises where !ex.isCardio {
            var points: [Double] = []
            for record in store.history.reversed() {
                if let rows = record.logs[ex.id], let top = WorkoutStyle.best(rows) { points.append(top) }
                if points.count == 5 { break }
            }
            if points.count > best.1.count { best = (ex.name, Array(points.reversed())) }
            if best.1.count == 5 { break }
        }
        return best
    }
    var body: some View {
        let data = series
        VStack(alignment: .leading, spacing: 6) {
            if let value = data.values.last {
                Text(data.name).font(.headline)
                Text(value.formatted() + " кг").font(.title.bold()).foregroundStyle(theme.acc)
                Text("Максимальный вес · тренировок: \(data.values.count)").font(.subheadline).foregroundStyle(theme.mut)
                graph(data.values)
            } else {
                Text("График появится после первой тренировки с весом.").font(.subheadline).foregroundStyle(theme.mut)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).card(radius: 24)
    }
    private func graph(_ values: [Double]) -> some View {
        let lo = values.min() ?? 0, hi = values.max() ?? 0
        let accent = theme.acc
        return Canvas { context, size in
            var path = Path()
            for (i, weight) in values.enumerated() {
                let x = values.count == 1 ? size.width / 2 : 5 + (size.width - 10) * CGFloat(i) / CGFloat(values.count - 1)
                let y = hi == lo ? size.height / 2 : 5 + (size.height - 10) * CGFloat((hi - weight) / (hi - lo))
                let point = CGPoint(x: x, y: y)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                context.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(accent))
            }
            context.stroke(path, with: .color(accent), lineWidth: 2.5)
        }.frame(height: 74).accessibilityLabel(values.map { $0.formatted() }.joined(separator: ", ") + " кг")
    }
}

struct StyleTimer: View {
    let style: WorkoutStyle
    let fraction: Double
    @Environment(\.theme) private var theme
    var body: some View {
        let color = theme.rest, track = theme.line
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            if style == .focus {
                context.translateBy(x: center.x, y: center.y)
                for i in 0..<20 {
                    let r = center.x - 2 - CGFloat(i)
                    let ellipse = CGRect(x: -r, y: -85, width: r * 2, height: 170)
                    context.stroke(Path(ellipseIn: ellipse), with: .color(color.opacity(0.36)), lineWidth: 0.6)
                    context.rotate(by: .degrees(9))
                }
            } else {
                let count = style == .volt ? 72 : 41
                for i in 0..<count {
                    var tick = Path()
                    if style == .volt {
                        let a = Double(i) * 2 * Double.pi / Double(count)
                        let radius = center.x - 4
                        let inner = radius - (i % 6 == 0 ? 20 : 13)
                        let dx = CGFloat(sin(a)), dy = CGFloat(-cos(a))
                        tick.move(to: CGPoint(x: center.x + radius * dx, y: center.y + radius * dy))
                        tick.addLine(to: CGPoint(x: center.x + inner * dx, y: center.y + inner * dy))
                    } else {
                        let x = 4 + CGFloat(i) * (size.width - 8) / CGFloat(count - 1)
                        tick.move(to: CGPoint(x: x, y: size.height - 36))
                        tick.addLine(to: CGPoint(x: x, y: size.height - (i % 5 == 0 ? 4 : 16)))
                    }
                    let active = Double(i) / Double(count) < fraction
                    context.stroke(tick, with: .color(active ? color : track), style: StrokeStyle(lineWidth: style == .volt ? 5 : 3, lineCap: .round))
                }
            }
        }.accessibilityHidden(true)
    }
}
