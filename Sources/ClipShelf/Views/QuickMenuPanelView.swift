import AppKit
import SwiftUI

@MainActor
final class QuickMenuViewModel: ObservableObject {
    @Published var rowsRevealed: Bool = false
    @Published var activeItemID: UUID?
    @Published var copiedItemID: UUID?
    @Published var pressedItemID: UUID?
    @Published var openSessionID: Int = 0

    func prepareForOpen(firstItemID: UUID?) {
        rowsRevealed = false
        copiedItemID = nil
        pressedItemID = nil
        activeItemID = firstItemID
        openSessionID += 1
    }

    func revealRows(reduceMotion: Bool) {
        if reduceMotion {
            rowsRevealed = true
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            self?.rowsRevealed = true
        }
    }

    func moveSelection(delta: Int, in items: [ClipItem]) {
        guard !items.isEmpty else {
            activeItemID = nil
            return
        }
        guard let currentID = activeItemID,
              let index = items.firstIndex(where: { $0.id == currentID }) else {
            activeItemID = items.first?.id
            return
        }
        let nextIndex = max(0, min(items.count - 1, index + delta))
        activeItemID = items[nextIndex].id
    }
}

struct QuickMenuPanelView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var viewModel: QuickMenuViewModel

    let onSelectItem: (ClipItem, Bool) -> Void
    let onOpenFullPanel: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlightNamespace

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private var pinnedItems: [ClipItem] {
        Array(store.items.filter { $0.isPinned }.prefix(6))
    }

    private var recentItems: [ClipItem] {
        Array(store.items.filter { !$0.isPinned }.prefix(max(1, store.settings.quickMenuItemLimit)))
    }

    var allMenuItems: [ClipItem] {
        pinnedItems + recentItems
    }

    private var willAutoPaste: Bool {
        store.settings.autoPasteOnSelect && PasteHelper.isAccessibilityGranted(prompt: false)
    }

    var body: some View {
        ZStack {
            PanelBackdropView()

            VStack(spacing: 0) {
                headerBar
                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.22 : 0.4)

                if allMenuItems.isEmpty {
                    emptyView
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            if !pinnedItems.isEmpty {
                                sectionLabel("PINNED", systemImage: "pin.fill", tint: .orange)
                                    .padding(.top, 2)
                                ForEach(Array(pinnedItems.enumerated()), id: \.element.id) { idx, item in
                                    menuRow(item: item, shortcutNumber: nil, cascadeIndex: idx)
                                }
                            }

                            if !recentItems.isEmpty {
                                sectionLabel(
                                    willAutoPaste ? "RECENT · CLICK TO PASTE" : "RECENT · CLICK TO COPY",
                                    systemImage: "clock.arrow.circlepath",
                                    tint: .secondary
                                )
                                .padding(.top, pinnedItems.isEmpty ? 2 : 8)

                                let offset = pinnedItems.count
                                ForEach(Array(recentItems.enumerated()), id: \.element.id) { idx, item in
                                    menuRow(
                                        item: item,
                                        shortcutNumber: idx < 9 ? idx + 1 : nil,
                                        cascadeIndex: offset + idx
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                    }
                    .clipSoftScrollEdge()
                    .frame(maxHeight: 410)
                }

                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.22 : 0.4)
                footerBar
            }
        }
        .frame(width: DesignMetrics.quickMenuWidth)
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.quickMenuCornerRadius, style: .continuous))
        .clipSpecularBorder(cornerRadius: DesignMetrics.quickMenuCornerRadius)
        .onAppear {
            viewModel.revealRows(reduceMotion: reduceMotion)
        }
        .onChange(of: viewModel.openSessionID) { _ in
            viewModel.revealRows(reduceMotion: reduceMotion)
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .clipSymbolBounce(value: viewModel.openSessionID, enabled: !reduceMotion)
            }
            .frame(width: 22, height: 22)

            Text("Quick Copy")
                .font(.system(size: 13, weight: .semibold))

            Text("\(store.items.count)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)
                .clipNumericTransition()
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.07))
                .clipShape(Capsule())

            Spacer()

            Button {
                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                    store.isPaused.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.isPaused ? "pause.fill" : "waveform")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(store.isPaused ? .orange : .green)
                        .clipSymbolReplaceTransition()
                        .clipSymbolPulse(isActive: !store.isPaused, enabled: !reduceMotion)
                    Text(store.isPaused ? "Paused" : "Live")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(store.isPaused ? .orange : .primary.opacity(0.85))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule()
                        .fill(store.isPaused ? Color.orange.opacity(0.15) : Color.green.opacity(0.12))
                )
            }
            .buttonStyle(.plain)
            .help(store.isPaused ? "Resume capture" : "Pause capture")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private func sectionLabel(_ title: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(tint)
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.4)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    private func menuRow(item: ClipItem, shortcutNumber: Int?, cascadeIndex: Int) -> some View {
        let isActive = viewModel.activeItemID == item.id
        let isCopied = viewModel.copiedItemID == item.id
        let isPressed = viewModel.pressedItemID == item.id
        let category = store.category(for: item.categoryID)
        let thumbnail = item.isImage ? store.image(for: item) : nil
        let revealed = viewModel.rowsRevealed || reduceMotion

        return QuickMenuRowCard(
            item: item,
            category: category,
            thumbnail: thumbnail,
            shortcutNumber: shortcutNumber,
            isActive: isActive,
            isCopied: isCopied,
            isPressed: isPressed,
            showSourceApp: store.settings.showSourceApp,
            relativeTime: Self.relativeFormatter.localizedString(for: item.copiedAt, relativeTo: Date()),
            highlightNamespace: highlightNamespace,
            reduceMotion: reduceMotion,
            onTap: {
                let optionHeld = NSApp.currentEvent?.modifierFlags.contains(.option) == true
                onSelectItem(item, optionHeld)
            },
            onPin: {
                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                    store.togglePin(item)
                }
            }
        )
        .opacity(revealed ? 1.0 : 0.0)
        .offset(y: revealed ? 0 : -8)
        .scaleEffect(revealed ? 1.0 : 0.965)
        .animation(DesignMetrics.cascadeSpring(index: cascadeIndex, reduceMotion: reduceMotion), value: revealed)
        .onHover { hovering in
            if hovering {
                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                    viewModel.activeItemID = item.id
                }
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 26, weight: .light))
                .foregroundColor(.secondary.opacity(0.75))
            Text("Nothing copied yet")
                .font(.system(size: 12.5, weight: .semibold))
            Text("Copy any text, styled text, or image with ⌘C and it will appear here instantly.")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button(action: onOpenFullPanel) {
                HStack(spacing: 5) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 10.5, weight: .medium))
                    Text("Full Window")
                        .font(.system(size: 11, weight: .medium))
                    Text(store.settings.hotkeyPreset.displayLabel)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            Spacer()

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")

            Button(action: onQuit) {
                Image(systemName: "power")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Quit ClipShelf")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }
}

private struct QuickMenuRowCard: View {
    let item: ClipItem
    let category: ClipCategory?
    let thumbnail: NSImage?
    let shortcutNumber: Int?
    let isActive: Bool
    let isCopied: Bool
    let isPressed: Bool
    let showSourceApp: Bool
    let relativeTime: String
    let highlightNamespace: Namespace.ID
    let reduceMotion: Bool
    let onTap: () -> Void
    let onPin: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            // Visual thumbnail or semantic icon badge
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.primary.opacity(0.14), lineWidth: 1)
                    )
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(iconTint.opacity(isCopied ? 0.22 : (isActive ? 0.18 : 0.11)))
                    Image(systemName: isCopied ? "checkmark" : iconName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(isCopied ? .green : iconTint)
                        .clipSymbolReplaceTransition()
                }
                .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.previewTitle)
                    .font(.system(size: 12, weight: item.customLabel != nil ? .semibold : .medium))
                    .foregroundColor(isCopied ? .green : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 5) {
                    if let category {
                        Text(category.name)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(category.color.swiftUIColor)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 0.5)
                            .background(category.color.swiftUIColor.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    if item.isRichText && !item.isImage {
                        Text("Styled")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.purple)
                    }
                    Text(relativeTime)
                    if showSourceApp, let app = item.sourceAppName, !app.isEmpty {
                        Text("·")
                        Text(app)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            }

            Spacer(minLength: 4)

            if isCopied {
                Text("Copied!")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.green)
                    .transition(.scale.combined(with: .opacity))
            } else if isActive {
                Button(action: onPin) {
                    Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                        .font(.system(size: 10.5))
                        .foregroundColor(item.isPinned ? .orange : .secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help(item.isPinned ? "Unpin" : "Pin clip")
                .transition(.opacity.combined(with: .scale(scale: 0.85)))
            } else if let shortcutNumber {
                Text("\(shortcutNumber)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
                    .frame(width: 19, height: 19)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            ZStack {
                if isCopied {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.green.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.green.opacity(0.45), lineWidth: 1)
                        )
                } else if isActive {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(DesignMetrics.usesLiquidGlass ? 0.14 : 0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.accentColor.opacity(0.30), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "quickMenuHighlight", in: highlightNamespace)
                }
            }
        }
        .scaleEffect(isPressed && !reduceMotion ? 0.968 : 1.0)
        .offset(x: isActive && !reduceMotion ? 2 : 0)
        .contentShape(Rectangle())
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: isPressed)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: isCopied)
        .onTapGesture(perform: onTap)
    }

    private var iconName: String {
        if item.isPinned { return "pin.fill" }
        if item.isRichText { return "textformat" }
        if item.isLink { return "link" }
        if item.isMultiLine { return "text.alignleft" }
        return "doc.text"
    }

    private var iconTint: Color {
        if item.isPinned { return .orange }
        if let category { return category.color.swiftUIColor }
        if item.isRichText { return .purple }
        if item.isLink { return .indigo }
        return .accentColor
    }
}
