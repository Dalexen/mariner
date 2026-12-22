import AppKit // Supplies NSColor.
import SwiftUI // Supplies Color.

/// Sizes that several views have to agree on.
enum Metrics {
    static let tabs: CGFloat = 40 // The tab strip, which is also the title bar.
    static let navigation: CGFloat = 58 // The Navigation Toolbar with its labelled buttons.
    static let location: CGFloat = 38 // The Location Toolbar.
    static let personal: CGFloat = 30 // The Personal Toolbar.
    static let folded: CGFloat = 10 // A toolbar that is folded away leaves its grip.
    static let status: CGFloat = 26 // The status bar.
}

/// Mariner's colors, for light and dark mode.
enum Palette {
    /// Makes a color that follows the appearance of the window.
    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in // AppKit asks again when the appearance changes.
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua // One of these two.
            let value = isDark ? dark : light // Written as 0xRRGGBB.
            return NSColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1) // Split into its parts.
        })
    }

    static let barTop = dynamic(0xE4E7E8, 0x30373A) // The lit edge of a toolbar.
    static let barBottom = dynamic(0xCFD4D6, 0x262C2F) // The shaded edge of a toolbar.
    static let strip = dynamic(0xB4BDC0, 0x181D1F) // Behind the tabs.
    static let highlight = dynamic(0xFAFBFB, 0x465054) // The bright line of a bevel.
    static let shadow = dynamic(0x98A3A7, 0x121618) // The dark line of a bevel.
    static let field = dynamic(0xFFFFFF, 0x14191B) // Where text is typed.
    static let ink = dynamic(0x1D2628, 0xE6ECED) // Text.
    static let faint = dynamic(0x5A676B, 0x9AA8AC) // Less important text.
    static let teal = dynamic(0x00686B, 0x4FC4C2) // Mariner's own color.
    static let amber = dynamic(0xC97A12, 0xF4B24C) // The light of the comets.
    static let alarm = dynamic(0xB3261E, 0xFF8A80) // Warnings.
    static let privateTop = dynamic(0xD9D3E4, 0x37304A) // Toolbars of private windows, lit edge.
    static let privateBottom = dynamic(0xC4BBD4, 0x2B253B) // Toolbars of private windows, shaded edge.
}

/// The raised look of a toolbar.
struct BarBackground: View {
    var isPrivate = false // Private windows are violet.

    /// A soft slope with a bright line above and a dark line below.
    var body: some View {
        LinearGradient(colors: isPrivate ? [Palette.privateTop, Palette.privateBottom] : [Palette.barTop, Palette.barBottom], startPoint: .top, endPoint: .bottom) // The slope.
            .overlay(alignment: .top) { Palette.highlight.frame(height: 1) } // The bright line.
            .overlay(alignment: .bottom) { Palette.shadow.frame(height: 1) } // The dark line.
    }
}

/// Buttons that are flat until the pointer comes near, then raised, then pressed in.
struct BevelButtonStyle: ButtonStyle {
    /// Draws one state of the button.
    func makeBody(configuration: Configuration) -> some View {
        Bevel(isPressed: configuration.isPressed) { configuration.label } // A view, because it needs state of its own.
    }

    /// The drawing itself.
    private struct Bevel<Label: View>: View {
        let isPressed: Bool // Whether the mouse button is down.
        @ViewBuilder let label: Label // What the button shows.
        @State private var isHovered = false // Whether the pointer is over it.
        @Environment(\.isEnabled) private var isEnabled // Whether it can be used.

        /// The label with its edges.
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 5, style: .continuous) // Slightly rounded, unlike in 1997.
            let edge = isPressed ? [Palette.shadow, Palette.highlight] : [Palette.highlight, Palette.shadow] // Light falls from above.
            label // The content.
                .foregroundStyle(isEnabled ? Palette.ink : Palette.faint.opacity(0.55)) // Faded when it cannot be used.
                .background { if isHovered && isEnabled { shape.fill(isPressed ? Palette.barBottom : Palette.barTop) } } // The raised surface.
                .overlay { if isHovered && isEnabled { shape.strokeBorder(LinearGradient(colors: edge, startPoint: .top, endPoint: .bottom)) } } // Its edges.
                .contentShape(shape) // The gaps between the letters count too.
                .onHover { isHovered = $0 } // Follows the pointer.
        }
    }
}
