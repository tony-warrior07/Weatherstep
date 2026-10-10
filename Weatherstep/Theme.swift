import SwiftUI

// Single source of truth for the app's visual identity. Every color decision
// lives here so the weather-driven dynamic background/color system is a change
// to this file only — no view code changes required.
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
    /// This is the *neutral* background — the fallback when no weather is known.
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
    ///
    /// Deliberately *not* weather-dependent. Interaction affordances must mean
    /// the same thing regardless of conditions, so the Start button and chart
    /// bars keep this color while the surfaces around them re-theme. Weather
    /// emphasis uses `Palette.accent` instead.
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
    static let cardPadding: CGFloat = 22

    /// Which fill a `themedCard` uses.
    enum CardSurfaceKind {
        /// The regular card surface (weather header, map).
        case standard
        /// A variant of the page background, for data surfaces like the
        /// calories chart that should stay distinct from the page.
        case chart
    }

    /// Hero metrics (step count, timer) use this SF Rounded style.
    static func hero(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

// MARK: - Weather palette

extension Theme {
    /// A complete set of surface colors for one weather state.
    ///
    /// Every family keeps light mode light and dark mode dark, shifting *hue and
    /// temperature* rather than lightness. That is what keeps `.primary` and
    /// `.secondary` text legible no matter what the sky is doing — the theming
    /// never fights the type.
    struct Palette: Equatable {
        let backgroundTop: Color
        let backgroundBottom: Color
        let cardBackground: Color
        /// Emphasis color for weather itself (the condition glyph, alert icons).
        /// Distinct from `Theme.accent`, which stays reserved for interaction.
        let accent: Color

        /// Today's original colors: what the app shows before weather is known,
        /// and the safe fallback whenever a forecast is unavailable.
        static let neutral = Palette(
            backgroundTop: Theme.background,
            backgroundBottom: Theme.background,
            cardBackground: Theme.cardBackground,
            accent: Theme.accent
        )
    }

    /// Palette for a weather condition, or `.neutral` when it isn't known.
    static func palette(for condition: WeatherCondition?, isDaylight: Bool) -> Palette {
        guard let condition else { return .neutral }

        switch condition {
        case .clear where isDaylight:
            return Palette(
                backgroundTop: adaptive(light: (255, 249, 238), dark: (34, 29, 23)),
                backgroundBottom: adaptive(light: (253, 240, 219), dark: (43, 36, 27)),
                cardBackground: adaptive(light: (255, 253, 248), dark: (44, 38, 31)),
                accent: adaptive(light: (204, 126, 36), dark: (238, 186, 104))
            )
        case .clear:
            // Clear at night is a genuinely different mood, not a darker day.
            return Palette(
                backgroundTop: adaptive(light: (241, 243, 253), dark: (18, 20, 34)),
                backgroundBottom: adaptive(light: (229, 233, 250), dark: (26, 29, 48)),
                cardBackground: adaptive(light: (252, 253, 255), dark: (32, 35, 54)),
                accent: adaptive(light: (120, 110, 196), dark: (176, 172, 240))
            )
        case .mostlyClear, .partlyCloudy:
            return Palette(
                backgroundTop: adaptive(light: (246, 247, 250), dark: (27, 29, 34)),
                backgroundBottom: adaptive(light: (235, 238, 244), dark: (35, 38, 45)),
                cardBackground: adaptive(light: (255, 255, 255), dark: (43, 46, 53)),
                accent: adaptive(light: (150, 120, 190), dark: (206, 186, 232))
            )
        case .overcast:
            return Palette(
                backgroundTop: adaptive(light: (240, 241, 244), dark: (25, 26, 30)),
                backgroundBottom: adaptive(light: (228, 231, 236), dark: (33, 35, 40)),
                cardBackground: adaptive(light: (252, 253, 255), dark: (41, 43, 48)),
                accent: adaptive(light: (120, 128, 140), dark: (168, 176, 190))
            )
        case .drizzle, .rain:
            return Palette(
                backgroundTop: adaptive(light: (233, 239, 248), dark: (21, 27, 38)),
                backgroundBottom: adaptive(light: (218, 228, 241), dark: (28, 35, 48)),
                cardBackground: adaptive(light: (250, 253, 255), dark: (36, 44, 58)),
                accent: adaptive(light: (74, 120, 178), dark: (138, 182, 232))
            )
        case .heavyRain:
            return Palette(
                backgroundTop: adaptive(light: (226, 234, 246), dark: (19, 25, 37)),
                backgroundBottom: adaptive(light: (208, 220, 238), dark: (25, 32, 46)),
                cardBackground: adaptive(light: (247, 251, 255), dark: (34, 41, 55)),
                accent: adaptive(light: (58, 104, 166), dark: (126, 172, 228))
            )
        case .snow:
            return Palette(
                backgroundTop: adaptive(light: (240, 246, 253), dark: (23, 27, 35)),
                backgroundBottom: adaptive(light: (227, 237, 250), dark: (30, 36, 46)),
                cardBackground: adaptive(light: (252, 254, 255), dark: (36, 42, 52)),
                accent: adaptive(light: (96, 140, 186), dark: (162, 200, 236))
            )
        case .fog:
            return Palette(
                backgroundTop: adaptive(light: (238, 239, 237), dark: (27, 28, 28)),
                backgroundBottom: adaptive(light: (227, 229, 227), dark: (35, 36, 36)),
                cardBackground: adaptive(light: (251, 251, 250), dark: (42, 43, 43)),
                accent: adaptive(light: (128, 132, 132), dark: (178, 182, 182))
            )
        case .thunderstorm:
            return Palette(
                backgroundTop: adaptive(light: (236, 232, 246), dark: (25, 21, 36)),
                backgroundBottom: adaptive(light: (221, 214, 238), dark: (33, 27, 46)),
                cardBackground: adaptive(light: (252, 250, 255), dark: (40, 34, 54)),
                accent: adaptive(light: (122, 84, 180), dark: (188, 158, 236))
            )
        }
    }

    /// Convenience for the common case: theme from whatever the store last
    /// loaded, falling back to neutral when there is nothing.
    static func palette(for forecast: SessionForecast?) -> Palette {
        guard let forecast else { return .neutral }
        return palette(for: forecast.current.condition, isDaylight: forecast.current.isDaylight)
    }

    /// Builds one SwiftUI Color that resolves per appearance, so a single value
    /// works for backgrounds, charts and materials without any view needing to
    /// read `colorScheme`.
    private static func adaptive(light: (Int, Int, Int), dark: (Int, Int, Int)) -> Color {
        Color(UIColor { trait in
            let rgb = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(rgb.0) / 255,
                green: CGFloat(rgb.1) / 255,
                blue: CGFloat(rgb.2) / 255,
                alpha: 1
            )
        })
    }
}

// MARK: - Environment

private struct WeatherPaletteKey: EnvironmentKey {
    static let defaultValue = Theme.Palette.neutral
}

extension EnvironmentValues {
    /// The active weather palette. Injected once at the root so every screen
    /// re-themes together without any view reaching into the weather store.
    var weatherPalette: Theme.Palette {
        get { self[WeatherPaletteKey.self] }
        set { self[WeatherPaletteKey.self] = newValue }
    }
}

// MARK: - View helpers

extension View {
    /// Paints the app background edge to edge while keeping content inside the
    /// safe area. Only the background ignores the safe area, so the content
    /// above it never slides under the Dynamic Island or tab bar.
    func appBackground() -> some View {
        modifier(AppBackgroundModifier())
    }

    /// Wraps content in a themed card: continuous-corner rounded rectangle on
    /// the shared card background color for the current weather palette.
    func themedCard(padding: CGFloat = Theme.cardPadding) -> some View {
        modifier(ThemedCardModifier(padding: padding, kind: .standard))
    }

    /// Wraps content in a card filled with a variant of the current page
    /// background, so a data surface stays distinguishable from the page it sits
    /// on instead of reading as a foreign white block.
    func themedChartCard(padding: CGFloat = Theme.cardPadding) -> some View {
        modifier(ThemedCardModifier(padding: padding, kind: .chart))
    }

    /// Solid card corner in any color context (e.g. map snapshots).
    func themedCardCorner() -> some View {
        clipShape(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
    }
}

private struct AppBackgroundModifier: ViewModifier {
    @Environment(\.weatherPalette) private var palette

    func body(content: Content) -> some View {
        content.background(
            LinearGradient(
                colors: [palette.backgroundTop, palette.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            // Smooth color transitions when weather changes — this is what makes
            // the dynamic background feel alive rather than a hard cut between
            // palettes. The gradient itself stays static (no animation loop) so
            // the colors settle naturally with the rest of the UI.
            .animation(.easeInOut(duration: 1.5), value: palette)
            .ignoresSafeArea()
        )
    }
}

/// The background-tinted card fill: the page background lifted toward the card
/// surface.
///
/// Composed as a layered fill rather than as new hand-tuned colors, so it stays
/// a *derivation* of the active palette: every weather condition and both
/// appearances stay consistent with no extra color literals to keep in sync
/// with `palette(for:isDaylight:)`. The lift direction is what makes this work
/// in both modes — the card surface is lighter than the background in light and
/// dark alike.
private struct TintedCardSurface: View {
    @Environment(\.weatherPalette) private var palette

    /// How far the surface is lifted from the page background toward the card
    /// surface. Low enough to keep reading as "a variation of the background",
    /// high enough that the card edge stays visible.
    private let lift: Double = 0.6

    var body: some View {
        palette.backgroundBottom
            .overlay(palette.cardBackground.opacity(lift))
    }
}

private struct ThemedCardModifier: ViewModifier {
    @Environment(\.weatherPalette) private var palette
    var padding: CGFloat
    var kind: Theme.CardSurfaceKind

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(surface)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous))
    }

    /// Only the chart card is tinted; every other card keeps the regular card
    /// surface, so the app still reads as one visual family.
    @ViewBuilder private var surface: some View {
        switch kind {
        case .chart: TintedCardSurface()
        case .standard: palette.cardBackground
        }
    }
}
