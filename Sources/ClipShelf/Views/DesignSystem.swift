import AppKit
import SwiftUI

/// Centralized design tokens and availability-gated Liquid Glass / motion helpers.
/// Automatically adopts native macOS 26 Tahoe & macOS 27 Golden Gate APIs when built
/// with Xcode 26+ (Swift 6.2+) and running on macOS 26+, with clean Material fallbacks
/// on macOS 13–15.
enum DesignMetrics {
    static var usesLiquidGlass: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            return true
        }
        #endif
        return false
    }

    static var activeDesignEngineName: String {
        #if compiler(>=6.2)
        if #available(macOS 27.0, *) {
            return "Liquid Glass (macOS 27 Golden Gate)"
        } else if #available(macOS 26.0, *) {
            return "Liquid Glass (macOS 26 Tahoe)"
        }
        #endif
        if #available(macOS 15.0, *) {
            return "Standard Material (macOS Sequoia)"
        } else {
            return "Standard Material"
        }
    }

    static let panelWidth: CGFloat = 840
    static let panelHeight: CGFloat = 556
    static let quickMenuWidth: CGFloat = 424
    static let quickMenuHeight: CGFloat = 690
    static var quickMenuCornerRadius: CGFloat { usesLiquidGlass ? 22 : 16 }
    static var panelCornerRadius: CGFloat { usesLiquidGlass ? 24 : 16 }
    static var cardCornerRadius: CGFloat { usesLiquidGlass ? 14 : 10 }
    static var rowCornerRadius: CGFloat { usesLiquidGlass ? 10 : 8 }

    static func quickMenuGridCardHeight(panelHeight: CGFloat, fontScale: CGFloat) -> CGFloat {
        // Reserve ~134pt for top toolbar/tabs/bottom bar and ~50pt for vertical grid padding + 3 gaps
        let baseFromHeight = (panelHeight - 184) / 4
        let minForFont: CGFloat = 112 * max(0.88, min(1.38, fontScale))
        return round(max(minForFont, min(210, baseFromHeight)))
    }

    static func snappySpring(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)
    }

    static func morphSpring(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.76)
    }

    static func cascadeSpring(index: Int, reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        let delay = min(Double(index) * 0.024, 0.22)
        return .spring(response: 0.34, dampingFraction: 0.78).delay(delay)
    }

    static func gentleEase(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.16)
    }
}

/// Groups neighboring Liquid Glass controls so their surfaces sample, blend, and morph
/// together instead of rendering independently (Apple Liquid Glass best practice).
struct ClipGlassContainer<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
        }
        #else
        content()
        #endif
    }
}

/// Active panel background: transparent on macOS 26+ where `AppDelegate` embeds
/// the SwiftUI view directly inside a native `NSGlassEffectView` (avoiding glass-on-glass),
/// or `NSVisualEffectView` on macOS 13–15, plus optional theme tint washes.
struct PanelBackdropView: View {
    var theme: AppTheme = .system

    var body: some View {
        ZStack {
            #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                // Subtle luminous wash so dark text and controls stay crisp without blocking refraction
                LinearGradient(
                    colors: [
                        Color.primary.opacity(0.03),
                        Color.clear,
                        Color.primary.opacity(0.025)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            }
            #else
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            #endif

            theme.backdropOverlay
        }
    }
}

/// Animated active pill indicator using Liquid Glass morphing on macOS 26+
/// and `matchedGeometryEffect` on macOS 13–15.
struct MorphingFilterPill: View {
    let namespace: Namespace.ID
    let tint: Color

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Capsule()
                .fill(Color.clear)
                .glassEffect(Glass.regular.tint(tint).interactive(), in: Capsule())
                .glassEffectTransition(.matchedGeometry)
                .glassEffectID("clipShelfActiveFilterPill", in: namespace)
        } else {
            Capsule()
                .fill(tint)
                .matchedGeometryEffect(id: "clipShelfActiveFilterPill", in: namespace)
        }
        #else
        Capsule()
            .fill(tint)
            .matchedGeometryEffect(id: "clipShelfActiveFilterPill", in: namespace)
        #endif
    }
}

/// Floating Liquid Glass toast pill for instant action confirmations.
struct ToastPillView: View {
    let message: String
    let iconName: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: iconName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(iconColor)
                .clipSymbolReplaceTransition()
            Text(message)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(DesignMetrics.usesLiquidGlass ? .primary : .white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .clipToastSurface()
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
    }

    private var iconColor: Color {
        if message.localizedCaseInsensitiveContains("paused") {
            return .orange
        } else if message.localizedCaseInsensitiveContains("deleted") || message.localizedCaseInsensitiveContains("cleared") {
            return .red
        } else if message.localizedCaseInsensitiveContains("pinned") {
            return .orange
        } else {
            return .green
        }
    }
}

extension View {
    @ViewBuilder
    fileprivate func clipToastSurface() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffect(Glass.regular, in: Capsule())
        } else {
            self.background(Capsule().fill(Color.black.opacity(0.80)))
        }
        #else
        self.background(Capsule().fill(Color.black.opacity(0.80)))
        #endif
    }

    @ViewBuilder
    func clipGlassSurface<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let style: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            self.glassEffect(style, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.12), lineWidth: 1))
        }
        #else
        self.background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(Color.primary.opacity(0.12), lineWidth: 1))
        #endif
    }

    @ViewBuilder
    func clipGlassButton(prominent: Bool = false, tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            if prominent {
                if let tint {
                    self.buttonStyle(.glassProminent).tint(tint)
                } else {
                    self.buttonStyle(.glassProminent)
                }
            } else {
                if let tint {
                    self.buttonStyle(.glass).tint(tint)
                } else {
                    self.buttonStyle(.glass)
                }
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
        #else
        if prominent {
            self.buttonStyle(.borderedProminent)
        } else {
            self.buttonStyle(.bordered)
        }
        #endif
    }

    @ViewBuilder
    func clipCircleButtonShape() -> some View {
        if #available(macOS 14.0, *) {
            self.buttonBorderShape(.circle)
        } else {
            self.buttonBorderShape(.roundedRectangle)
        }
    }

    @ViewBuilder
    func clipSoftScrollEdge() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            self
        }
        #else
        self
        #endif
    }

    @ViewBuilder
    func clipNumericTransition() -> some View {
        if #available(macOS 14.0, *) {
            self.contentTransition(.numericText())
        } else {
            self
        }
    }

    @ViewBuilder
    func clipSymbolReplaceTransition() -> some View {
        if #available(macOS 14.0, *) {
            self.contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }

    @ViewBuilder
    func clipSymbolBounce<T: Equatable>(value: T, enabled: Bool = true) -> some View {
        if #available(macOS 14.0, *), enabled {
            self.symbolEffect(.bounce, value: value)
        } else {
            self
        }
    }

    @ViewBuilder
    func clipSymbolPulse(isActive: Bool, enabled: Bool = true) -> some View {
        if #available(macOS 14.0, *), enabled {
            self.symbolEffect(.pulse.byLayer, options: .repeating, isActive: isActive)
        } else {
            self
        }
    }

    @ViewBuilder
    func clipSpecularBorder(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self.overlay(
            shape.stroke(
                LinearGradient(
                    colors: [
                        Color.white.opacity(DesignMetrics.usesLiquidGlass ? 0.34 : 0.22),
                        Color.primary.opacity(0.08),
                        Color.primary.opacity(0.14)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
    }
}

extension CategoryColor {
    var swiftUIColor: Color {
        switch self {
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .orange: return .orange
        case .green: return .green
        case .teal: return .teal
        case .indigo: return .indigo
        case .red: return .red
        case .gray: return .gray
        }
    }
}

extension AppTheme {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light, .warmPaper: return .light
        case .dark, .midnight: return .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light, .warmPaper: return NSAppearance(named: .aqua)
        case .dark, .midnight: return NSAppearance(named: .darkAqua)
        }
    }

    @ViewBuilder
    var backdropOverlay: some View {
        switch self {
        case .system:
            EmptyView()
        case .light:
            Color.white.opacity(DesignMetrics.usesLiquidGlass ? 0.22 : 0.35)
        case .dark:
            Color.black.opacity(DesignMetrics.usesLiquidGlass ? 0.28 : 0.38)
        case .midnight:
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.07, blue: 0.16).opacity(DesignMetrics.usesLiquidGlass ? 0.62 : 0.78),
                    Color(red: 0.09, green: 0.06, blue: 0.20).opacity(DesignMetrics.usesLiquidGlass ? 0.66 : 0.82)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .warmPaper:
            Color(red: 0.98, green: 0.95, blue: 0.89).opacity(DesignMetrics.usesLiquidGlass ? 0.52 : 0.70)
        }
    }

    var cardTintColor: Color {
        switch self {
        case .midnight:
            return Color(red: 0.13, green: 0.15, blue: 0.28).opacity(0.84)
        case .warmPaper:
            return Color(red: 1.0, green: 0.985, blue: 0.95).opacity(0.88)
        case .dark:
            return Color(NSColor.controlBackgroundColor).opacity(0.76)
        case .light, .system:
            return Color(NSColor.controlBackgroundColor).opacity(0.72)
        }
    }
}

extension AppAccent {
    var swiftUIColor: Color {
        switch self {
        case .purple: return .purple
        case .blue: return .blue
        case .teal: return .teal
        case .green: return .green
        case .orange: return .orange
        case .pink: return .pink
        case .indigo: return .indigo
        }
    }
}


