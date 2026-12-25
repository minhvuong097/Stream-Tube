import SwiftUI

extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else {
            self = .accentColor
            return
        }
        let red = Double((value & 0xFF0000) >> 16) / 255.0
        let green = Double((value & 0x00FF00) >> 8) / 255.0
        let blue = Double(value & 0x0000FF) / 255.0
        self = Color(.sRGB, red: red, green: green, blue: blue, opacity: 1)
    }
}

enum AppTheme {
    static let accentChoices: [(name: String, hex: String)] = [
        ("Crimson", "#FF0033"),
        ("Red", "#E53935"),
        ("Orange", "#FB8C00"),
        ("Amber", "#F9A825"),
        ("Green", "#2E7D32"),
        ("Teal", "#00897B"),
        ("Blue", "#1E88E5"),
        ("Indigo", "#3949AB"),
        ("Purple", "#8E24AA"),
        ("Pink", "#D81B60"),
    ]

    static func accent(_ settings: AppSettings) -> Color {
        Color(hex: settings.accentHex)
    }

    static func colorScheme(_ theme: ThemeMode) -> ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension View {
    /// A rounded card background that works on both iOS and macOS.
    func cardBackground(cornerRadius: CGFloat = 14) -> some View {
        self
            .background(Color.gray.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
