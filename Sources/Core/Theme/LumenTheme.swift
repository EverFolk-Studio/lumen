import SwiftUI

/// OLED Cinema design tokens for Lumen.
///
/// The palette is dark-first: pure black backgrounds, layered charcoal
/// surfaces and a warm projector-amber accent. Every colour comes from the
/// asset catalog so light mode stays clean and accessible.
enum LumenTheme {
    enum Colors {
        /// Warm projector amber (`#F59E0B` in dark mode).
        static let accent = Color("LumenAccent")
        static let onAccent = Color.black
        /// `#000000` in dark mode, off-white in light mode.
        static let background = Color("LumenBackground")
        /// `#121212` in dark mode.
        static let surface = Color("LumenSurface")
        /// `#1C1C1E` in dark mode.
        static let elevatedSurface = Color("LumenElevatedSurface")
        static let primaryText = Color("LumenPrimaryText")
        static let secondaryText = Color("LumenSecondaryText")
        static let separator = Color("LumenSeparator")
        static let danger = Color("LumenDanger")
        static let success = Color("LumenSuccess")
        /// `#DC2626`, used for the live indicator.
        static let live = Color("LumenLive")
    }

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let sm: CGFloat = 12
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 14
        static let large: CGFloat = 22
        static let pill: CGFloat = 999
    }

    enum Typography {
        static var hero: Font {
            .system(.largeTitle, design: .rounded, weight: .bold)
        }

        static var title: Font {
            .system(.title2, design: .rounded, weight: .semibold)
        }

        static var sectionTitle: Font {
            .system(.headline, design: .rounded, weight: .semibold)
        }

        static var body: Font {
            .system(.body, design: .default, weight: .regular)
        }

        static var caption: Font {
            .system(.caption, design: .default, weight: .medium)
        }

        static var code: Font {
            .system(.largeTitle, design: .monospaced, weight: .semibold)
        }
    }
}

extension View {
    /// Fills the screen with the OLED background, extending under the safe area.
    func lumenScreenBackground() -> some View {
        modifier(LumenScreenBackground())
    }
}

private struct LumenScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(LumenTheme.Colors.background.ignoresSafeArea())
    }
}
