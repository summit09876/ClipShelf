import AppKit
import SwiftUI

enum NotchGlowStyle {
    case text
    case richText
    case image
    case copiedFromMenu
    case pinned

    var colors: [Color] {
        switch self {
        case .text:
            return [.cyan, .blue, .indigo, .purple, .cyan]
        case .richText:
            return [.purple, .pink, .blue, .cyan, .purple]
        case .image:
            return [.pink, .orange, .purple, .magentaCompat, .pink]
        case .copiedFromMenu:
            return [.green, .mint, .cyan, .green]
        case .pinned:
            return [.orange, .yellow, .pink, .orange]
        }
    }

    var iconName: String {
        switch self {
        case .text: return "doc.on.clipboard.fill"
        case .richText: return "textformat"
        case .image: return "photo.fill"
        case .copiedFromMenu: return "checkmark.circle.fill"
        case .pinned: return "pin.fill"
        }
    }

    var primaryColor: Color {
        switch self {
        case .text: return .cyan
        case .richText: return .purple
        case .image: return .pink
        case .copiedFromMenu: return .green
        case .pinned: return .orange
        }
    }
}

private extension Color {
    static var magentaCompat: Color {
        Color(red: 0.96, green: 0.24, blue: 0.68)
    }
}

@MainActor
final class NotchGlowViewModel: ObservableObject {
    @Published var isExpanded: Bool = false
    @Published var title: String = "Copied"
    @Published var preview: String = ""
    @Published var style: NotchGlowStyle = .text
    @Published var thumbnail: NSImage?
    @Published var hasNotch: Bool = false
    @Published var baseWidth: CGFloat = 180
    @Published var baseHeight: CGFloat = 32
    @Published var triggerCount: Int = 0
}

/// Manages a click-through, non-activating Dynamic Island overlay hugging the MacBook notch
/// (or top center on non-notched displays) that expands and glows smoothly whenever you copy.
@MainActor
final class NotchGlowController {
    private let viewModel = NotchGlowViewModel()
    private var panel: NSPanel?
    private var collapseWorkItem: DispatchWorkItem?
    private var hideWorkItem: DispatchWorkItem?

    private let windowWidth: CGFloat = 390
    private let windowHeight: CGFloat = 108

    func show(item: ClipItem, thumbnail: NSImage?, overrideStyle: NotchGlowStyle? = nil, titleOverride: String? = nil) {
        let style: NotchGlowStyle = overrideStyle ?? {
            if item.isImage { return .image }
            if item.isRichText { return .richText }
            return .text
        }()

        let title: String = titleOverride ?? {
            if item.isImage { return "Image Saved" }
            if item.isRichText { return "Styled Text Saved" }
            if item.isLink { return "Link Saved" }
            return "Copied"
        }()

        let preview: String = {
            if item.isImage {
                return item.formattedImageDimensions ?? item.previewTitle
            }
            return item.previewTitle
        }()

        show(title: title, preview: preview, style: style, thumbnail: thumbnail)
    }

    func show(title: String, preview: String, style: NotchGlowStyle, thumbnail: NSImage?) {
        collapseWorkItem?.cancel()
        hideWorkItem?.cancel()

        guard let screen = targetScreen() else { return }
        let notchMetrics = Self.detectNotchMetrics(for: screen)

        viewModel.hasNotch = notchMetrics.hasNotch
        viewModel.baseWidth = notchMetrics.width
        viewModel.baseHeight = notchMetrics.height
        viewModel.title = title
        viewModel.preview = preview
        viewModel.style = style
        viewModel.thumbnail = thumbnail
        viewModel.triggerCount += 1

        let panel = ensurePanel()
        let x = round(screen.frame.midX - (windowWidth / 2))
        let y = notchMetrics.hasNotch
            ? screen.frame.maxY - windowHeight
            : screen.visibleFrame.maxY - windowHeight - 4
        panel.setFrame(NSRect(x: x, y: y, width: windowWidth, height: windowHeight), display: true)
        panel.orderFrontRegardless()

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            viewModel.isExpanded = true
        } else {
            // Brief frame delay ensures the spring always expands cleanly from the notch silhouette
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                    self?.viewModel.isExpanded = true
                }
            }
        }

        let collapse = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if reduceMotion {
                self.viewModel.isExpanded = false
            } else {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    self.viewModel.isExpanded = false
                }
            }
            let hide = DispatchWorkItem { [weak self] in
                self?.panel?.orderOut(nil)
            }
            self.hideWorkItem = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.40, execute: hide)
        }
        collapseWorkItem = collapse
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.85, execute: collapse)
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }

        let hostingView = NSHostingView(rootView: NotchGlowView(viewModel: viewModel))
        hostingView.sizingOptions = []
        hostingView.frame = NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight)
        hostingView.autoresizingMask = [.width, .height]

        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: windowWidth, height: windowHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.contentView = hostingView
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = false
        newPanel.ignoresMouseEvents = true
        newPanel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        newPanel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        newPanel.hidesOnDeactivate = false

        self.panel = newPanel
        return newPanel
    }

    private func targetScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private struct NotchMetrics {
        let hasNotch: Bool
        let width: CGFloat
        let height: CGFloat
    }

    private static func detectNotchMetrics(for screen: NSScreen) -> NotchMetrics {
        let safeTop = screen.safeAreaInsets.top
        if safeTop > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let notchWidth = max(140, screen.frame.width - left.width - right.width)
            return NotchMetrics(hasNotch: true, width: notchWidth, height: safeTop)
        }
        return NotchMetrics(hasNotch: false, width: 120, height: 10)
    }
}

private struct NotchGlowView: View {
    @ObservedObject var viewModel: NotchGlowViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pillWidth: CGFloat {
        viewModel.isExpanded ? 316 : viewModel.baseWidth
    }

    private var pillHeight: CGFloat {
        if viewModel.hasNotch {
            return viewModel.isExpanded ? max(viewModel.baseHeight + 36, 68) : viewModel.baseHeight
        } else {
            return viewModel.isExpanded ? 52 : 6
        }
    }

    private var topCornerRadius: CGFloat {
        viewModel.hasNotch ? 0 : (pillHeight / 2)
    }

    private var bottomCornerRadius: CGFloat {
        viewModel.hasNotch ? (viewModel.isExpanded ? 24 : 11) : (pillHeight / 2)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !viewModel.isExpanded || reduceMotion)) { timeline in
            let angle = reduceMotion
                ? 35.0
                : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0) * 120.0

            let shape = NotchIslandShape(
                topRadius: topCornerRadius,
                bottomRadius: bottomCornerRadius
            )

            VStack(spacing: 0) {
                if !viewModel.hasNotch {
                    Spacer().frame(height: 6)
                }

                ZStack(alignment: viewModel.hasNotch ? .bottom : .center) {
                    // Ambient rotating luminous outer glow
                    shape
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: viewModel.style.colors),
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: viewModel.isExpanded ? 5.5 : 0
                        )
                        .blur(radius: viewModel.isExpanded ? 11 : 0)
                        .opacity(viewModel.isExpanded ? 0.92 : 0)

                    // Solid obsidian Dynamic Island body
                    shape
                        .fill(Color.black)

                    // Crisp glowing perimeter hairline
                    shape
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(colors: viewModel.style.colors),
                                center: .center,
                                angle: .degrees(angle)
                            ),
                            lineWidth: viewModel.isExpanded ? 1.8 : 0
                        )
                        .opacity(viewModel.isExpanded ? 1.0 : 0)

                    // Subtle inner content (drops in below the hardware notch camera housing)
                    if viewModel.isExpanded {
                        HStack(spacing: 10) {
                            if let thumbnail = viewModel.thumbnail {
                                Image(nsImage: thumbnail)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 28, height: 28)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color.white.opacity(0.28), lineWidth: 1)
                                    )
                            } else {
                                ZStack {
                                    Circle()
                                        .fill(viewModel.style.primaryColor.opacity(0.22))
                                    Image(systemName: viewModel.style.iconName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(viewModel.style.primaryColor)
                                        .clipSymbolBounce(value: viewModel.triggerCount, enabled: !reduceMotion)
                                }
                                .frame(width: 28, height: 28)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(viewModel.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(viewModel.preview)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(Color.white.opacity(0.72))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }

                            Spacer(minLength: 4)

                            Image(systemName: "sparkle")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(viewModel.style.primaryColor)
                                .shadow(color: viewModel.style.primaryColor.opacity(0.9), radius: 5)
                                .clipSymbolPulse(isActive: viewModel.isExpanded, enabled: !reduceMotion)
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, viewModel.hasNotch ? 8 : 0)
                        .transition(.opacity.combined(with: .scale(scale: 0.90)))
                    }
                }
                .frame(width: pillWidth, height: pillHeight)
                .opacity(viewModel.hasNotch ? 1.0 : (viewModel.isExpanded ? 1.0 : 0.0))

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
}

/// Custom macOS 13+ compatible shape flush with the top screen edge on notched MacBooks
/// and capsule-rounded on external/non-notched monitors.
private struct NotchIslandShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let tr = min(topRadius, rect.width / 2, rect.height / 2)
        let br = min(bottomRadius, rect.width / 2, rect.height / 2)
        var path = Path()

        path.move(to: CGPoint(x: rect.minX + tr, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        if tr > 0 {
            path.addArc(
                center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr),
                radius: tr,
                startAngle: .degrees(-90),
                endAngle: .degrees(0),
                clockwise: false
            )
        }

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        if br > 0 {
            path.addArc(
                center: CGPoint(x: rect.maxX - br, y: rect.maxY - br),
                radius: br,
                startAngle: .degrees(0),
                endAngle: .degrees(90),
                clockwise: false
            )
        }

        path.addLine(to: CGPoint(x: rect.minX + br, y: rect.maxY))
        if br > 0 {
            path.addArc(
                center: CGPoint(x: rect.minX + br, y: rect.maxY - br),
                radius: br,
                startAngle: .degrees(90),
                endAngle: .degrees(180),
                clockwise: false
            )
        }

        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tr))
        if tr > 0 {
            path.addArc(
                center: CGPoint(x: rect.minX + tr, y: rect.minY + tr),
                radius: tr,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
        }

        path.closeSubpath()
        return path
    }
}
