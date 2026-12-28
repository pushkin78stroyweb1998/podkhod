import SwiftUI
import UIKit

enum Fmt {
    static let ru = Locale(identifier: "ru_RU")

    static func clock(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func countdown(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    static func long(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func weight(_ w: Double) -> String {
        if w.truncatingRemainder(dividingBy: 1) == 0 { return String(Int(w)) }
        return String(format: "%.1f", w).replacingOccurrences(of: ".", with: ",")
    }

    static func tonnageShort(_ kg: Double) -> String {
        kg >= 1000 ? String(format: "%.1f т", kg / 1000).replacingOccurrences(of: ".", with: ",") : "\(Int(kg)) кг"
    }

    static func tonnageFull(_ kg: Double) -> String {
        let f = NumberFormatter()
        f.locale = ru
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: kg)) ?? "\(Int(kg))") + " кг"
    }

    static func date(_ d: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = ru
        f.dateFormat = format
        return f.string(from: d)
    }

    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n10 = n % 10, n100 = n % 100
        if n10 == 1 && n100 != 11 { return one }
        if (2...4).contains(n10) && !(12...14).contains(n100) { return few }
        return many
    }
}

// MARK: - Buttons & cards

struct BigButtonStyle: ButtonStyle {
    var bg: Color
    var fg: Color
    var height: CGFloat = 56
    var font: Font = .system(size: 17, weight: .bold)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(fg)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.78)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(bg, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 1), value: configuration.isPressed)
    }
}

struct CardBackground: ViewModifier {
    @Environment(\.theme) private var theme
    var radius: CGFloat
    var border: Color?
    var lineWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .background(theme.s1, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(border ?? theme.line, lineWidth: lineWidth)
            )
    }
}

extension View {
    func pillSurface(_ theme: AppTheme) -> some View {
        background(theme.s1, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
            .contentShape(Capsule())
    }

    func card(radius: CGFloat = 26, border: Color? = nil, lineWidth: CGFloat = 1) -> some View {
        modifier(CardBackground(radius: radius, border: border, lineWidth: lineWidth))
    }
}

struct NumBadge: View {
    let text: String
    var active: Bool = true
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .heavy))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(active ? theme.acc : theme.s2, in: Capsule())
            .foregroundStyle(active ? theme.onAcc : theme.mut)
    }
}

struct SectionTitle: View {
    let text: String
    @Environment(\.theme) private var theme

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(theme.mut)
            .padding(.horizontal, 4)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .bold))
                .tracking(-0.4)
                .monospacedDigit()
                .foregroundStyle(theme.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(.system(size: 12)).foregroundStyle(theme.mut)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .card(radius: 23)
    }
}

struct Pill: View {
    let text: String
    var color: Color
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}

struct ProgressBar: View {
    var value: Double
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.s2)
                Capsule().fill(theme.acc).frame(width: max(0, g.size.width * min(1, value)))
            }
        }
        .frame(height: 4)
        .animation(.spring(response: 0.4, dampingFraction: 1), value: value)
    }
}

struct RestRing: View {
    var remaining: Double
    var color: Color
    var track: Color
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, remaining)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

// MARK: - Exercise art

@MainActor
enum ArtCache {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage? {
        if let c = cache[name] { return c }
        guard let path = Bundle.main.path(forResource: name, ofType: "jpg"),
              let img = UIImage(contentsOfFile: path) else { return nil }
        cache[name] = img
        return img
    }
}

/// Штриховой рисунок: в тёмных темах — светлые линии, в светлых — тёмные.
struct ArtImage: View {
    let name: String
    @Environment(\.theme) private var theme

    var body: some View {
        if name.hasPrefix("photo:") {
            if let data = Data(base64Encoded: String(name.dropFirst(6).dropLast(2))), let ui = UIImage(data: data) {
                Image(uiImage: ui).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 9))
            } else { Image(systemName: "dumbbell").foregroundStyle(theme.acc) }
        } else if let ui = ArtCache.image(name) {
            if theme.isDark {
                Image(uiImage: ui).resizable().scaledToFit().colorInvert().blendMode(.screen).opacity(0.92)
            } else {
                Image(uiImage: ui).resizable().scaledToFit().blendMode(.multiply)
            }
        }
    }
}

struct ExerciseArt: View {
    let image: String
    var height: CGFloat = 104
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            if CardioKind(rawValue: image) != nil {
                CardioArt(name: image, size: height)
            } else {
                ArtImage(name: "\(image)_1")
                if !image.hasPrefix("photo:") { ArtImage(name: "\(image)_2") }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .padding(6)
        .background(theme.s2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .compositingGroup()
    }
}

struct ArtThumb: View {
    let image: String
    @Environment(\.theme) private var theme

    var body: some View {
        ArtImage(name: "\(image)_1")
            .padding(4)
            .frame(width: 64, height: 48)
            .background(theme.s2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .compositingGroup()
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}