import SwiftUI

// Single source of truth for the app's visual identity. Every color decision
// lives here so a future weather-driven dynamic background/color system is a
// change to this file only — no view code changes required.
//
// Design philosophy (Apple HIG: clarity, deference, depth):
// - Clarity: semantic foreground styles (.primary/.secondary) over decorative color.
// - Deference: one calm background, content inside continuous-corner cards.
// - Depth: a single accent color, used sparingly for emphasis and interaction.
//
// Colors are built with UIColor dynamic providers so a single SwiftUI Color
// resolves correctly everywhere (backgrounds, charts, system materials)
// without views needing to query colorScheme themselves.
enum Theme {
    /// App background: warm paper gray in light mode, deep soft charcoal in dark.
    /// Fixed pair for now; replace with a weather-driven value later.
    static let background = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 28 / 255, green: 29 / 255, blue: 31 / 255, alpha: 1)   // deep charcoal
            : UIColor(red: 242 / 255, green: 242 / 255, blue: 244 / 255, alpha: 1) // soft paper
    })

    /// Card surfaces: slightly elevated off the background in both modes.
    static let cardBackground = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 44 / 255, green: 45 / 255, blue: 48 / 255, alpha: 1)   // elevated charcoal
            : UIColor(red: 255 / 255, green: 255 / 255, blue: 255 / 255, alpha: 1) // white card
    })

    /// The app accent: used for bars, highlights, and the primary action.
    /// Starts as the chart's familiar violet; swap freely once weather theming lands.
    static let accent = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 224 / 255, green: 160 / 255, blue: 224 / 255, alpha: 1) // lifted violet
            : UIColor(red: 175 / 255, green: 76 / 255, blue: 172 / 255, alpha: 1)  // violet
    })

    /// Destructive/stop color for the running state's Stop control.
    static let stop = Color(.systemRed)

    /// Corner radius shared by every card so surfaces align visually.
    static let cardCornerRadius: CGFloat = 26

    /// Standard inner padding for card content.
    static let cardPadding: CGFloat = 28

    /// Hero metrics (step count, timer) use this SF Rounded style.
    static func hero(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - View helpers

extension View {
    /// Paints the app background edge to edge while keeping content inside the
    /// safe area. Only the background color ignores the safe area, so the
    /// content above it never slides under the Dynamic Island or tab bar.
    func appBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    /// Wraps content in a themed card: continuous-corner rounded rectangle on
    /// the shared card background color.
    func themedCard(padding: CGFloat = Theme.cardPadding) -> some View {
        modifier(ThemedCardModifier(padding: padding))
    }

    /// Solid card corner in any color context (e.g. map snapshots).
    func themedCardCorner() -> some View {
        clipShape(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
    }
}

private struct ThemedCardModifier: ViewModifier {
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Theme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
    }
}
