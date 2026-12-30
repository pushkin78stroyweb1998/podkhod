import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Тема оформления. Палитры согласованы в брендбуке v0.1.
struct AppTheme: Identifiable {
    let id: String
    let name: String
    let isDark: Bool
    let bg: Color
    let s1: Color
    let s2: Color
    let line: Color
    let fg: Color
    let mut: Color
    let acc: Color
    let onAcc: Color
    let rest: Color
    let onRest: Color
    let stop: Color

    static let all: [AppTheme] = [
        AppTheme(id: "graphite", name: "Графит", isDark: true,
                 bg: Color(hex: 0x0E1116), s1: Color(hex: 0x171B22), s2: Color(hex: 0x222833), line: Color(hex: 0x2A313D),
                 fg: Color(hex: 0xF2F4F7), mut: Color(hex: 0x8A94A6), acc: Color(hex: 0x2BD576), onAcc: Color(hex: 0x03170B),
                 rest: Color(hex: 0xFFB020), onRest: Color(hex: 0x2A1A00), stop: Color(hex: 0xFF5A5F)),
        AppTheme(id: "light", name: "Светлая", isDark: false,
                 bg: Color(hex: 0xF2F4F8), s1: Color(hex: 0xFFFFFF), s2: Color(hex: 0xE9EDF3), line: Color(hex: 0xDDE3EB),
                 fg: Color(hex: 0x0F172A), mut: Color(hex: 0x64748B), acc: Color(hex: 0x2563EB), onAcc: Color(hex: 0xFFFFFF),
                 rest: Color(hex: 0xF97316), onRest: Color(hex: 0xFFFFFF), stop: Color(hex: 0xE5484D)),
        AppTheme(id: "neon", name: "Неон", isDark: true,
                 bg: Color(hex: 0x000000), s1: Color(hex: 0x0E0E11), s2: Color(hex: 0x1A1A20), line: Color(hex: 0x24242C),
                 fg: Color(hex: 0xFFFFFF), mut: Color(hex: 0x8B8B99), acc: Color(hex: 0xC6FF3D), onAcc: Color(hex: 0x0A0A0A),
                 rest: Color(hex: 0xFF3DCB), onRest: Color(hex: 0x1A0013), stop: Color(hex: 0xFF4D4D)),
        AppTheme(id: "sand", name: "Песок", isDark: false,
                 bg: Color(hex: 0xF5EFE6), s1: Color(hex: 0xFFFCF7), s2: Color(hex: 0xEDE4D7), line: Color(hex: 0xE2D7C7),
                 fg: Color(hex: 0x2B2420), mut: Color(hex: 0x8C7F73), acc: Color(hex: 0xD9643A), onAcc: Color(hex: 0xFFFFFF),
                 rest: Color(hex: 0x3A8D7B), onRest: Color(hex: 0xFFFFFF), stop: Color(hex: 0xC0392B)),
        AppTheme(id: "ocean", name: "Океан", isDark: true,
                 bg: Color(hex: 0x06182A), s1: Color(hex: 0x0C2338), s2: Color(hex: 0x133049), line: Color(hex: 0x1C3B57),
                 fg: Color(hex: 0xE8F4FF), mut: Color(hex: 0x7FA3C0), acc: Color(hex: 0x22D3EE), onAcc: Color(hex: 0x03222A),
                 rest: Color(hex: 0xA78BFA), onRest: Color(hex: 0x1A0F3A), stop: Color(hex: 0xFB7185)),
        AppTheme(id: "indigo", name: "Индиго", isDark: false,
                 bg: Color(hex: 0xF8F7F3), s1: Color(hex: 0xFFFFFF), s2: Color(hex: 0xE8E7FC), line: Color(hex: 0xDFDFE9),
                 fg: Color(hex: 0x191A2F), mut: Color(hex: 0x606072), acc: Color(hex: 0x4944D9), onAcc: Color(hex: 0xFFFFFF),
                 rest: Color(hex: 0x4944D9), onRest: Color(hex: 0xFFFFFF), stop: Color(hex: 0xCC413F)),
        AppTheme(id: "mint", name: "Мята", isDark: true,
                 bg: Color(hex: 0x081721), s1: Color(hex: 0x102733), s2: Color(hex: 0x173540), line: Color(hex: 0x25404C),
                 fg: Color(hex: 0xEDF6FB), mut: Color(hex: 0x9DB6C5), acc: Color(hex: 0x57EFCA), onAcc: Color(hex: 0x07271F),
                 rest: Color(hex: 0x57EFCA), onRest: Color(hex: 0x07271F), stop: Color(hex: 0xFF947A)),
    ]

    static func byID(_ id: String) -> AppTheme {
        all.first { $0.id == id } ?? all[0]
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: AppTheme = AppTheme.all[0]
}

extension EnvironmentValues {
    var theme: AppTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}