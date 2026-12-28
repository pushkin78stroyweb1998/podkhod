import SwiftUI

// MARK: - Карта тела

/// Схема тела спереди или сзади. Мышцы подсвечиваются и выбираются касанием.
struct BodyMap: View {
    let shapes: [BodyShape]
    /// Выбранная мышца (сильная подсветка).
    var selected: String?
    /// Основные / вспомогательные мышцы упражнения.
    var primary: Set<String> = []
    var secondary: Set<String> = []
    var onTap: ((String) -> Void)?
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            let scale = min(g.size.width / 100, g.size.height / 200)
            let dx = (g.size.width - 100 * scale) / 2
            let dy = (g.size.height - 200 * scale) / 2
            ZStack {
                ForEach(Array(shapes.enumerated()), id: \.offset) { _, shape in
                    let path = Self.path(shape, scale: scale, dx: dx, dy: dy)
                    path.fill(fill(shape.key))
                    path.stroke(theme.bg.opacity(0.9), lineWidth: 0.6)
                }
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                let x = (tap.location.x - dx) / scale, y = (tap.location.y - dy) / scale
                if let key = hit(x: x, y: y) { onTap?(key) }
            })
        }
        .aspectRatio(0.5, contentMode: .fit)
        .animation(.easeInOut(duration: 0.2), value: selected)
    }

    private func fill(_ key: String?) -> Color {
        guard let key else { return theme.s2.opacity(theme.isDark ? 1 : 0.9) }
        if key == selected { return theme.acc }
        if primary.contains(key) { return theme.acc.opacity(0.85) }
        if secondary.contains(key) { return theme.acc.opacity(0.38) }
        return theme.isDark ? theme.mut.opacity(0.32) : theme.mut.opacity(0.28)
    }

    /// Ближайшая мышца под пальцем: сначала попадание в контур, затем ближайший контур в радиусе 4 единиц.
    private func hit(x: Double, y: Double) -> String? {
        var best: (String, Double)?
        for s in shapes {
            guard let key = s.key else { continue }
            for poly in s.polys {
                let pts = stride(from: 0, to: poly.count - 1, by: 2).map { (poly[$0], poly[$0 + 1]) }
                if Self.contains(pts, x, y) { return key }
                let d = pts.map { hypot($0.0 - x, $0.1 - y) }.min() ?? .infinity
                if d < 4, d < (best?.1 ?? .infinity) { best = (key, d) }
            }
        }
        return best?.0
    }

    private static func contains(_ pts: [(Double, Double)], _ x: Double, _ y: Double) -> Bool {
        var inside = false
        var j = pts.count - 1
        for i in pts.indices {
            let (xi, yi) = pts[i], (xj, yj) = pts[j]
            if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi { inside.toggle() }
            j = i
        }
        return inside
    }

    static func path(_ shape: BodyShape, scale: Double, dx: Double, dy: Double) -> Path {
        var p = Path()
        for poly in shape.polys where poly.count >= 6 {
            p.move(to: CGPoint(x: poly[0] * scale + dx, y: poly[1] * scale + dy))
            for i in stride(from: 2, to: poly.count - 1, by: 2) {
                p.addLine(to: CGPoint(x: poly[i] * scale + dx, y: poly[i + 1] * scale + dy))
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Пара схем «спереди / сзади» для карточки упражнения.
struct BodyPair: View {
    let primary: [String]
    let secondary: [String]
    var height: CGFloat = 170
    @Environment(\.theme) private var theme

    var body: some View {
        let atlas = MuscleAtlas.bundled
        HStack(spacing: 18) {
            ForEach(0..<2, id: \.self) { i in
                let title = i == 0 ? "Спереди" : "Сзади"
                let shapes = i == 0 ? atlas.front : atlas.back
                VStack(spacing: 4) {
                    BodyMap(shapes: shapes, primary: Set(primary), secondary: Set(secondary))
                        .frame(height: height)
                    Text(title).font(.system(size: 11)).foregroundStyle(theme.mut)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(theme.s2.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MuscleLegend: View {
    @Environment(\.theme) private var theme
    var body: some View {
        HStack(spacing: 14) {
            dot(theme.acc.opacity(0.85), "основные")
            dot(theme.acc.opacity(0.38), "помогают")
        }
        .font(.system(size: 12))
        .foregroundStyle(theme.mut)
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12)
            Text(t)
        }
    }
}

// MARK: - Вкладка «Упражнения»

struct ExercisesTab: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var mode = DemoSeed.exerciseMode(for: DemoSeed.screen)
    @State private var path: [ExercisesRoute] = DemoSeed.exercisesPath

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Упражнения")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.top, 30)
                    Picker("", selection: $mode) {
                        Text("Мышцы").tag(0)
                        Text("Каталог").tag(1)
                        Text("Свой вес").tag(3)
                        Text("Кардио").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 6)

                if mode == 0 {
                    AtlasView()
                } else if mode == 3 {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            Text("Без дополнительного веса записывай только повторы. Для некоторых упражнений понадобится опора или турник.")
                                .font(.subheadline).foregroundStyle(theme.mut).padding(.vertical, 8)
                            ForEach(store.library.bodyweightItems) { item in
                                LibraryExerciseRow(exercise: item)
                            }
                        }.padding(.horizontal, 18).padding(.bottom, 24)
                    }
                } else if mode == 2 {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            Text("Выбери тренажёр и добавь его в программу. Длительность можно изменить в плане дня.")
                                .font(.subheadline).foregroundStyle(theme.mut).padding(.vertical, 8)
                            ForEach(store.library.exercises.filter { $0.isCardio }) { item in
                                LibraryExerciseRow(exercise: item)
                            }
                        }.padding(.horizontal, 18).padding(.bottom, 24)
                    }
                } else {
                    ExerciseCatalog()
                }
            }
            .themedTab()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ExercisesRoute.self) { route in
                switch route {
                case .exercise(let id): ExerciseDetailView(exerciseID: id)
                case .muscle(let key): MuscleDetailView(key: key)
                }
            }
        }
    }
}

/// Интерактивная карта: касание мышцы — описание и упражнения.
struct AtlasView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var front = true
    @State private var selected: String? = DemoSeed.screen == "atlas" ? "chest" : nil

    var body: some View {
        let atlas = MuscleAtlas.bundled
        ScrollView {
            VStack(spacing: 12) {
                ZStack(alignment: .topTrailing) {
                    BodyMap(shapes: front ? atlas.front : atlas.back, selected: selected) { key in
                        withAnimation(.easeInOut(duration: 0.2)) { selected = key }
                    }
                    .frame(height: 380)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)

                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { front.toggle() }
                    } label: {
                        Label(front ? "Сзади" : "Спереди", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .frame(height: 34)
                            .background(theme.s2, in: Capsule())
                            .foregroundStyle(theme.fg)
                    }
                    .buttonStyle(.plain)
                    .padding(10)
                }
                .background(theme.s1, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(theme.line, lineWidth: 1))

                if let key = selected, let m = atlas.info(key) {
                    NavigationLink(value: ExercisesRoute.muscle(key)) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(m.name).font(.system(size: 19, weight: .heavy)).foregroundStyle(theme.fg)
                                Spacer()
                                Pill(text: "\(m.exerciseCount) упр.", color: theme.acc)
                                Image(systemName: "chevron.right").foregroundStyle(theme.mut)
                            }
                            Text(m.location).font(.system(size: 14)).foregroundStyle(theme.mut)
                                .multilineTextAlignment(.leading)
                            Text(m.function).font(.system(size: 14)).foregroundStyle(theme.fg)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("Нажми на мышцу на схеме, чтобы узнать, где она и какие упражнения её тренируют.")
                        .font(.system(size: 14))
                        .foregroundStyle(theme.mut)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }

                SectionTitle("Все группы мышц")
                VStack(spacing: 0) {
                    ForEach(atlas.muscles) { m in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selected = m.key
                                front = atlas.side(of: m.key)
                            }
                        } label: {
                            HStack {
                                Circle().fill(selected == m.key ? theme.acc : theme.mut.opacity(0.35)).frame(width: 10, height: 10)
                                Text(m.name).font(.system(size: 15)).foregroundStyle(theme.fg)
                                Spacer()
                                Text("\(m.exerciseCount)").font(.system(size: 14)).foregroundStyle(theme.mut)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if m.key != atlas.muscles.last?.key {
                            Rectangle().fill(theme.line).frame(height: 1).padding(.leading, 38)
                        }
                    }
                }
                .card(radius: 16)

                Text("Схема тела: react-body-highlighter (MIT)")
                    .font(.system(size: 11)).foregroundStyle(theme.mut)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
    }
}

/// Мышца: описание + упражнения, где она основная и где помогает.
struct MuscleDetailView: View {
    let key: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let atlas = MuscleAtlas.bundled
        let m = atlas.info(key)
        let lib = store.library.exercises
        let main = lib.filter { $0.primary.contains(key) }
        let helps = lib.filter { $0.secondary.contains(key) && !$0.primary.contains(key) }
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 18) {
                    BodyMap(shapes: atlas.front, selected: key).frame(height: 180)
                    BodyMap(shapes: atlas.back, selected: key).frame(height: 180)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .card()

                if let m {
                    Text(m.latin).font(.system(size: 13).italic()).foregroundStyle(theme.mut).padding(.horizontal, 4)
                    infoBlock("Где находится", m.location)
                    infoBlock("За что отвечает", m.function)
                    infoBlock("Совет", m.tip)
                }

                if !main.isEmpty {
                    SectionTitle("Основная нагрузка · \(main.count)")
                    ForEach(main) { e in LibraryExerciseRow(exercise: e) }
                }
                if !helps.isEmpty {
                    SectionTitle("Помогает · \(helps.count)")
                    ForEach(helps) { e in LibraryExerciseRow(exercise: e) }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .foregroundStyle(theme.fg)
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(m?.name ?? "Мышца")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func infoBlock(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(theme.mut)
            Text(text).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16)
    }
}

/// Строка упражнения со ссылкой на карточку.
struct LibraryExerciseRow: View {
    let exercise: LibraryExercise
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationLink(value: ExercisesRoute.exercise(exercise.id)) {
            HStack(spacing: 12) {
                ArtThumb(image: exercise.image)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.fg)
                        .multilineTextAlignment(.leading)
                    Text("\(exercise.group) · \(exercise.equip)")
                        .font(.system(size: 12)).foregroundStyle(theme.mut)
                }
                Spacer(minLength: 4)
                if !store.days(containing: exercise.id).isEmpty {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.acc).font(.system(size: 15))
                }
                Image(systemName: "chevron.right").foregroundStyle(theme.mut).font(.system(size: 13, weight: .semibold))
            }
            .padding(10)
            .card(radius: 16)
        }
        .buttonStyle(.plain)
    }
}

/// Каталог всех упражнений: поиск и фильтры.
struct ExerciseCatalog: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var group: String?
    @State private var equip: String?

    var body: some View {
        let lib = store.library
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let items = lib.exercises
            .filter { group == nil || $0.group == group }
            .filter { equip == nil || $0.equip == equip }
            .filter { $0.matches(q) }
            .sorted {
                let a = lib.groups.firstIndex(of: $0.group) ?? 99, b = lib.groups.firstIndex(of: $1.group) ?? 99
                return a != b ? a < b : $0.name < $1.name
            }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.mut)
                    TextField("Поиск: жим, бицепс, присед…", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(theme.mut) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(theme.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                FilterChips(values: ["Все"] + lib.groups, selected: group ?? "Все") { group = $0 == "Все" ? nil : $0 }
                FilterChips(values: ["Любой снаряд"] + lib.equip, selected: equip ?? "Любой снаряд") {
                    equip = $0 == "Любой снаряд" ? nil : $0
                }
                Text("\(items.count) " + Fmt.plural(items.count, "упражнение", "упражнения", "упражнений") + " · ✓ — уже в твоей программе")
                    .font(.system(size: 12)).foregroundStyle(theme.mut).padding(.horizontal, 4)

                ForEach(items) { e in LibraryExerciseRow(exercise: e) }
                if items.isEmpty {
                    Text("Ничего не найдено").foregroundStyle(theme.mut).frame(maxWidth: .infinity).padding(30)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

struct FilterChips: View {
    let values: [String]
    let selected: String
    let onTap: (String) -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(values, id: \.self) { v in
                    let on = v == selected
                    Button { withAnimation(.easeInOut(duration: 0.15)) { onTap(v) } } label: {
                        Text(v)
                            .font(.system(size: 13, weight: on ? .bold : .medium))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(on ? theme.acc : theme.s1, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Color.clear : theme.line, lineWidth: 1))
                            .foregroundStyle(on ? theme.onAcc : theme.fg)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }
}

// MARK: - Карточка упражнения

struct ExerciseDetailView: View {
    let exerciseID: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var added: String?

    var body: some View {
        if let lib = store.library.get(exerciseID) {
            let ex = store.exercise(exerciseID) ?? Exercise(lib)
            let atlas = MuscleAtlas.bundled
            let stats = store.stats(for: exerciseID)
            let inDays = store.days(containing: exerciseID)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(ex.name).font(.system(size: 24, weight: .heavy)).tracking(-0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Pill(text: ex.group, color: theme.acc)
                        Pill(text: ex.equip, color: theme.rest)
                    }

                    ExerciseArt(image: ex.image, height: 190)
                    if ex.id.hasPrefix("bw_") {
                        Text(ex.note).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    }

                    SectionTitle("Какие мышцы работают")
                    BodyPair(primary: ex.primary, secondary: ex.secondary)
                    MuscleLegend().padding(.horizontal, 4)
                    VStack(alignment: .leading, spacing: 8) {
                        muscleLine("Основные", ex.primary, atlas)
                        if !ex.secondary.isEmpty { muscleLine("Помогают", ex.secondary, atlas) }
                    }

                    VStack(spacing: 0) {
                        kv("Инвентарь", ex.equipment)
                        Rectangle().fill(theme.line).frame(height: 1)
                        kv("Рекомендация", ex.isCardio ? ex.prescription : "\(ex.sets) × \(ex.reps) · отдых \(Fmt.clock(Double(ex.rest)))")
                    }
                    .padding(.horizontal, 14)
                    .card(radius: 16)

                    SectionTitle("Техника")
                    TechniqueSteps(technique: ex.technique)
                    if !ex.note.isEmpty && !ex.id.hasPrefix("bw_") {
                        Text(ex.note)
                            .font(.system(size: 13))
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(theme.rest.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    SectionTitle("Мои результаты")
                    if stats.sessions == 0 {
                        Text("Ещё не выполнялось. Результаты появятся после первой тренировки с этим упражнением.")
                            .font(.system(size: 14)).foregroundStyle(theme.mut)
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading).card(radius: 16)
                    } else if ex.isCardio {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Тренировок: \(stats.sessions)").font(.headline)
                            if let hint = store.lastTimeHint(ex.id) {
                                Text("Последний раз: " + hint).font(.subheadline).foregroundStyle(theme.mut)
                            }
                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).card(radius: 16)
                    } else {
                        HStack(spacing: 8) {
                            StatTile(value: stats.bestWeight.map { Fmt.weight($0) + " кг" } ?? "—", label: "лучший вес")
                            StatTile(value: "\(stats.sessions)", label: Fmt.plural(stats.sessions, "тренировка", "тренировки", "тренировок"))
                            StatTile(value: Fmt.tonnageShort(stats.tonnage), label: "тоннаж")
                        }
                        if let d = stats.lastDate {
                            Text("Последний раз \(Fmt.date(d, "d MMMM")): " + stats.lastSets.map {
                                "\($0.weight.isEmpty ? "—" : $0.weight)×\($0.reps.isEmpty ? "—" : $0.reps)"
                            }.joined(separator: " · "))
                            .font(.system(size: 13)).foregroundStyle(theme.mut).padding(.horizontal, 4)
                        }
                    }

                    SectionTitle("В моей программе")
                    VStack(spacing: 8) {
                        if !inDays.isEmpty {
                            Text("Есть в: " + inDays.map(\.title).joined(separator: ", "))
                                .font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                        }
                        let free = store.program.days.filter { d in !d.exercises.contains { $0.id == exerciseID } }
                        if !free.isEmpty {
                            Menu {
                                ForEach(free) { d in
                                    Button("\(d.letter) · \(d.title)") {
                                        store.addExercise(exerciseID, to: d.id)
                                        added = d.title
                                    }
                                }
                            } label: {
                                Label("Добавить в тренировку", systemImage: "plus")
                                    .font(.system(size: 17, weight: .bold))
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(theme.acc, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .foregroundStyle(theme.onAcc)
                            }
                        }
                        if let added {
                            Text("Добавлено в «\(added)»").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.acc)
                        }
                    }

                    Text(ex.isCardio ? "Кардио · Анимация движения" : "Иллюстрации: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)")
                        .font(.system(size: 11)).foregroundStyle(theme.mut).padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .foregroundStyle(theme.fg)
            .background(theme.bg.ignoresSafeArea())
            .navigationTitle(ex.group)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
        }
    }

    private func muscleLine(_ title: String, _ keys: [String], _ atlas: MuscleAtlas) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(theme.mut).frame(width: 82, alignment: .leading)
            FlowChips(items: keys.compactMap { k in atlas.info(k).map { (k, $0.name) } })
        }
        .padding(.horizontal, 4)
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(theme.mut)
            Spacer(minLength: 12)
            Text(v).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 14))
        .padding(.vertical, 11)
    }
}

/// Названия мышц-ссылок, переносятся по строкам.
struct FlowChips: View {
    let items: [(String, String)]
    @Environment(\.theme) private var theme

    var body: some View {
        WrapLayout(spacing: 6) {
            ForEach(items, id: \.0) { item in
                NavigationLink(value: ExercisesRoute.muscle(item.0)) {
                    Text(item.1)
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(theme.acc.opacity(0.16), in: Capsule())
                        .foregroundStyle(theme.acc)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Простой перенос элементов по строкам.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > width { x = 0; y += row + spacing; row = 0 }
            x += sz.width + spacing
            row = max(row, sz.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: min(maxX, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + sz.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            row = max(row, sz.height)
        }
    }
}

/// Шаги техники и блок «Частые ошибки».
struct TechniqueSteps: View {
    let technique: [String]
    @Environment(\.theme) private var theme

    var body: some View {
        let steps = technique.filter { !$0.hasPrefix("Частые ошибки") }
        let errors = technique.filter { $0.hasPrefix("Частые ошибки") }
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(i + 1)")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(theme.acc)
                        .frame(width: 22, height: 22)
                        .background(theme.s2, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text(step).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(errors, id: \.self) { e in
                VStack(alignment: .leading, spacing: 4) {
                    Label("Частые ошибки", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(theme.stop)
                    Text(e.replacingOccurrences(of: "Частые ошибки:", with: "").trimmingCharacters(in: .whitespaces))
                        .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.stop.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }
}