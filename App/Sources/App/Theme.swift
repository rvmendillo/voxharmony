import SwiftUI
import UIKit

/// The tokens of DESIGN.md.
enum Theme {
    static let surface = color(0xFFFFFF, dark: 0x17151F)
    static let raised = color(0xF4F2FB, dark: 0x221F2E)
    static let ink = color(0x1B1826, dark: 0xF4F2FB)
    static let secondary = color(0x5D586E, dark: 0xB6B0C8)
    static let indigo = color(0x4F46C8, dark: 0x8F88FF)
    static let purple = color(0x8E3BC4, dark: 0xC98BF2)
    static let lead = color(0x4F46C8, dark: 0xA9A3FF)
    static let danger = color(0xC4271B, dark: 0xFF8A7F)
    /// Harmony voices, in the order of the style.
    static let voices = [color(0xB4430A, dark: 0xFFB27A), color(0x0B7468, dark: 0x5FE0CF), color(0xB8235F, dark: 0xFF9CC2), color(0x4B7510, dark: 0xBCE36B)]
    static func voice(_ i: Int) -> Color { voices[i % voices.count] }
    /// Behind white text, the same in light and dark.
    static let button = Color(UIColor(rgb: 0x4F46C8))
    static let stopButton = Color(UIColor(rgb: 0xC4271B))
    static let brand = LinearGradient(colors: [Color(UIColor(rgb: 0x4F46C8)), Color(UIColor(rgb: 0x8E3BC4))],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)

    static let cardRadius: CGFloat = 22
    static let controlRadius: CGFloat = 14

    private static func color(_ light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// The text above and below a group of rows. The grey of the system has a contrast of 3.1 to 3.4, and small text needs 4.5.
struct Quiet: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(Theme.secondary) }
}

extension Section where Parent == Quiet, Content: View, Footer == EmptyView {
    init(titled title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { Quiet(title) })
    }
}

/// A large button with an icon, for the main actions.
struct MainButtonStyle: ButtonStyle {
    var fill = Theme.button
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

/// The quieter partner of `MainButtonStyle`.
struct SecondButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.indigo)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).stroke(Theme.indigo.opacity(0.35)))
            .opacity(configuration.isPressed ? 0.75 : isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

enum Format {
    /// 1:05
    static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// The same, for VoiceOver.
    static func spoken(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds).rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }
}
