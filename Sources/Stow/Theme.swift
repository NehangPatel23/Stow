import AppKit
import SwiftUI

/// Graphite ink on cool mist — one quiet desk surface, not a utility chrome kit.
struct Theme {
    var scheme: ColorScheme

    var background: Color {
        scheme == .dark
            ? Color(red: 0.09, green: 0.10, blue: 0.12)
            : Color(red: 0.94, green: 0.945, blue: 0.955)
    }

    var card: Color {
        scheme == .dark
            ? Color(red: 0.14, green: 0.15, blue: 0.17)
            : Color.white.opacity(0.78)
    }

    /// Soft wash behind the preview so the selected clip feels like the main plane.
    var previewWash: Color {
        scheme == .dark
            ? Color(red: 0.12, green: 0.13, blue: 0.15)
            : Color.white.opacity(0.42)
    }

    var highlight: Color {
        scheme == .dark
            ? Color(red: 0.78, green: 0.84, blue: 0.90).opacity(0.12)
            : Color(red: 0.18, green: 0.22, blue: 0.28).opacity(0.07)
    }

    var chip: Color {
        scheme == .dark
            ? Color.white.opacity(0.06)
            : Color.black.opacity(0.045)
    }

    var chipActive: Color {
        scheme == .dark
            ? Color(red: 0.78, green: 0.84, blue: 0.90).opacity(0.18)
            : Color(red: 0.18, green: 0.22, blue: 0.28).opacity(0.11)
    }

    var secondary: Color {
        scheme == .dark
            ? Color(red: 0.62, green: 0.65, blue: 0.70)
            : Color(red: 0.42, green: 0.45, blue: 0.50)
    }

    var pin: Color {
        Color(red: 0.72, green: 0.52, blue: 0.30)
    }

    var separator: Color {
        Color.primary.opacity(scheme == .dark ? 0.10 : 0.07)
    }

    var accent: Color {
        scheme == .dark
            ? Color(red: 0.82, green: 0.86, blue: 0.90)
            : Color(red: 0.18, green: 0.22, blue: 0.28)
    }

    var keycap: Color {
        scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)
    }

    var shadow: Color {
        Color.black.opacity(scheme == .dark ? 0.40 : 0.10)
    }

    /// Matches AppKit window chrome to SwiftUI surfaces.
    var nsBackground: NSColor {
        scheme == .dark
            ? NSColor(srgbRed: 0.09, green: 0.10, blue: 0.12, alpha: 1)
            : NSColor(srgbRed: 0.94, green: 0.945, blue: 0.955, alpha: 1)
    }

    func brandFont(size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded)
    }

    func titleFont(size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    func bodyFont(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    func monoFont(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// Soft light from the top-leading corner — atmosphere without a flat fill.
    @ViewBuilder
    var atmosphere: some View {
        ZStack {
            background
            RadialGradient(
                colors: [
                    accent.opacity(scheme == .dark ? 0.11 : 0.07),
                    .clear,
                ],
                center: UnitPoint(x: 0.08, y: 0.0),
                startRadius: 10,
                endRadius: scheme == .dark ? 520 : 480
            )
            LinearGradient(
                colors: [
                    pin.opacity(scheme == .dark ? 0.06 : 0.04),
                    .clear,
                ],
                startPoint: .topTrailing,
                endPoint: UnitPoint(x: 0.55, y: 0.45)
            )
        }
    }

    static var panelMotion: Animation {
        .snappy(duration: 0.28)
    }

    static var selectMotion: Animation {
        .snappy(duration: 0.20)
    }

    static var toastMotion: Animation {
        .spring(response: 0.38, dampingFraction: 0.86)
    }
}

enum StowSurface {
    case library
    case quickPick
}

enum PanelMetrics {
    static let quickWidth: CGFloat = 760
    static let librarySize = NSSize(width: 980, height: 640)

    @MainActor
    static func quickBand(for model: AppModel) -> CGFloat {
        let count = itemCount(model)
        let rows = CGFloat(max(count, 1))
        let rowHeight = model.preferences.rowDensity.listRowHeight
        let natural = rows * rowHeight + (model.selectedID == nil ? 12 : 36)
        return min(max(natural, 188), 340)
    }

    @MainActor
    static func quickSize(for model: AppModel, screenHeight: CGFloat) -> NSSize {
        let header: CGFloat = model.library == .snippets ? 236 : 200
        let banner: CGFloat = model.banner == nil ? 0 : 28
        let permission: CGFloat = model.showPermission ? 44 : 0
        let footer: CGFloat = (model.preferences.showShortcutFooter ? 52 : 40) + (model.undo == nil ? 0 : 42)
        let raw = header + banner + permission + quickBand(for: model) + footer
        let cap = max(320, min(640, screenHeight * 0.62))
        return NSSize(width: quickWidth, height: min(max(raw, 320), cap))
    }

    @MainActor
    private static func itemCount(_ model: AppModel) -> Int {
        model.library == .history ? model.flattenedHistory.count : model.visibleSnippets.count
    }
}

struct AppIconMark: View {
    var size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .shadow(color: .black.opacity(0.14), radius: size * 0.05, y: size * 0.025)
    }
}
