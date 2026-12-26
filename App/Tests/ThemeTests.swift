import SwiftUI
import XCTest
@testable import VoxHarmony

/// Text can be read in light and in dark: at least 4.5 to 1 against what lies behind it.
final class ThemeTests: XCTestCase {
    private func light(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: &a)
        func linear(_ v: CGFloat) -> Double { v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private func contrast(_ one: Color, _ other: Color, _ style: UIUserInterfaceStyle) -> Double {
        let a = light(one, style), b = light(other, style)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    func testTextStandsOut() {
        let texts: [(String, Color)] = [("ink", Theme.ink), ("secondary", Theme.secondary), ("indigo", Theme.indigo), ("danger", Theme.danger)]
        for style in [UIUserInterfaceStyle.light, .dark] {
            for (name, color) in texts {
                XCTAssertGreaterThanOrEqual(contrast(color, Theme.surface, style), 4.5, "\(name) on the surface, style \(style.rawValue)")
                XCTAssertGreaterThanOrEqual(contrast(color, Theme.raised, style), 4.5, "\(name) on a card, style \(style.rawValue)")
            }
            XCTAssertGreaterThanOrEqual(contrast(.white, Theme.button, style), 4.5)
            XCTAssertGreaterThanOrEqual(contrast(.white, Theme.stopButton, style), 4.5)
        }
    }
}
