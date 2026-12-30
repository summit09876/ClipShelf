import AppKit
import SwiftUI

enum QuickMenuTab: Equatable, Hashable {
    case all
    case pinned
    case category(String)

    var isGridLayout: Bool {
        self == .all
    }
}

@MainActor
final class QuickMenuViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var selectedTab: QuickMenuTab = .all
    @Published var isPinnedOpen: Bool = false
    @Published var isContentVisible: Bool = false
    @Published var activeItemID: UUID?
    @Published var hoveredItemID: UUID?
    @Published var copiedItemID: UUID?
    @Published var openSessionID: Int = 0
    @Published var focusSearchTrigger: Int = 0
    @Published var scrollRequestID: UUID?
    @Published var scrollRequestToken: Int = 0
    @Published var newCategoryDraft: CategoryEditorDraft?
    @Published var editingDraft: ClipEditDraft?

    var isPresentingModalSheet: Bool {
        newCategoryDraft != nil || editingDraft != nil
    }

    func prepareForOpen(firstItemID: UUID?) {
        isContentVisible = true
        copiedItemID = nil
        hoveredItemID = nil
        activeItemID = firstItemID
        openSessionID += 1
        focusSearchTrigger += 1
    }

    func filteredItems(from store: ClipboardStore) -> [ClipItem] {
        let filter: ClipFilter
        let categoryID: String?

        switch selectedTab {
        case .all:
            filter = .all
            categoryID = nil
        case .pinned:
            filter = .pinned
            categoryID = nil
        case .category(let id):
            filter = .all
            categoryID = id
        }

        let matched = store.filteredItems(search: searchText, filter: filter, categoryID: categoryID)
        let cap = max(store.settings.quickMenuItemLimit, 24)
        return Array(matched.prefix(cap))
    }

    func moveSelection(delta: Int, in items: [ClipItem]) {
        guard !items.isEmpty else {
            activeItemID = nil
            return
        }
        guard let currentID = activeItemID,
              let index = items.firstIndex(where: { $0.id == currentID }) else {
            let firstID = items.first?.id
            activeItemID = firstID
            scrollRequestID = firstID
            scrollRequestToken += 1
            return
        }
        let nextIndex = max(0, min(items.count - 1, index + delta))
        let nextID = items[nextIndex].id
        activeItemID = nextID
        scrollRequestID = nextID
        scrollRequestToken += 1
    }
}

struct QuickMenuPanelView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var viewModel: QuickMenuViewModel

    let onSelectItem: (ClipItem, Bool) -> Void
    let onOpenFullPanel: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    private let columns: [GridItem] = [
        GridItem(.flexible(minimum: 160), spacing: 10),
        GridItem(.flexible(minimum: 160), spacing: 10)
    ]

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d/M/yyyy"
        return formatter
    }()

    private func formattedDate(for date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return Self.timeFormatter.string(from: date)
        }
        return Self.shortDateFormatter.string(from: date)
    }

    private var visibleItems: [ClipItem] {
        viewModel.filteredItems(from: store)
    }

    private var fontScale: CGFloat {
        CGFloat(store.settings.fontScale)
    }

    private var accentColor: Color {
        store.settings.accentTheme.swiftUIColor
    }

    private var menuWidth: CGFloat {
        CGFloat(store.settings.quickMenuWidth)
    }

    private var menuHeight: CGFloat {
        CGFloat(store.settings.quickMenuHeight)
    }

    private var gridCardHeight: CGFloat {
        DesignMetrics.quickMenuGridCardHeight(panelHeight: menuHeight, fontScale: fontScale)
    }

    var body: some View {
        ZStack {
            PanelBackdropView(theme: store.settings.theme)

            VStack(spacing: 0) {
                topToolbar
                categoryTabStrip
                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.18 : 0.30)

                if visibleItems.isEmpty {
                    emptyView
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            if viewModel.selectedTab.isGridLayout {
                                gridContent
                            } else {
                                listContent
                            }
                        }
                        .id(viewModel.selectedTab)
                        .clipSoftScrollEdge()
                        .onChange(of: viewModel.scrollRequestToken) { _ in
                            if let targetID = viewModel.scrollRequestID {
                                proxy.scrollTo(targetID, anchor: .center)
                            }
                        }
                    }
                }

                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.18 : 0.30)
                bottomBar
            }
        }
        .frame(width: menuWidth, height: menuHeight)
        .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.quickMenuCornerRadius, style: .continuous))
        .clipSpecularBorder(cornerRadius: DesignMetrics.quickMenuCornerRadius)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .tint(accentColor)
        .onChange(of: viewModel.focusSearchTrigger) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                isSearchFocused = true
            }
        }
        .onChange(of: viewModel.searchText) { _ in
            viewModel.activeItemID = visibleItems.first?.id
        }
        .onChange(of: viewModel.selectedTab) { _ in
            viewModel.activeItemID = visibleItems.first?.id
        }
        .sheet(item: $viewModel.newCategoryDraft) { draft in
            CategoryEditorSheet(
                draft: draft,
                onSave: { name, symbol, color in
                    store.addCategory(name: name, symbolName: symbol, color: color)
                    viewModel.newCategoryDraft = nil
                },
                onCancel: {
                    viewModel.newCategoryDraft = nil
                }
            )
        }
        .sheet(item: $viewModel.editingDraft) { draft in
            ClipEditSheet(
                draft: draft,
                categories: store.categories,
                onSave: { newText, newLabel, newCategoryID in
                    store.updateItem(draft.item, newText: newText, newLabel: newLabel, newCategoryID: newCategoryID)
                    viewModel.editingDraft = nil
                },
                onCancel: {
                    viewModel.editingDraft = nil
                }
            )
        }
    }

    // MARK: - Grid Layout (All Tab Only)

    private var gridContent: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                PasteNowGridCardView(
                    item: item,
                    category: store.category(for: item.categoryID),
                    appIcon: store.appIcon(for: item.sourceBundleID),
                    thumbnail: item.isImage ? store.image(for: item) : nil,
                    richAttributedPreview: (item.isRichText && !item.isLink) ? store.cardAttributedPreview(for: item) : nil,
                    shortcutNumber: index < 9 ? index + 1 : nil,
                    timeText: formattedDate(for: item.copiedAt),
                    fontScale: fontScale,
                    cardHeight: gridCardHeight,
                    accentColor: accentColor,
                    cardTintColor: store.settings.theme.cardTintColor,
                    isActive: viewModel.activeItemID == item.id,
                    isHovered: viewModel.hoveredItemID == item.id,
                    isCopied: viewModel.copiedItemID == item.id,
                    onTap: {
                        let optionHeld = NSApp.currentEvent?.modifierFlags.contains(.option) == true
                        onSelectItem(item, optionHeld)
                    },
                    onPin: {
                        store.togglePin(item)
                    },
                    onHoverChange: { hovering in
                        if hovering {
                            viewModel.hoveredItemID = item.id
                            viewModel.activeItemID = item.id
                        } else if viewModel.hoveredItemID == item.id {
                            viewModel.hoveredItemID = nil
                        }
                    }
                )
                .contextMenu { cardContextMenu(for: item) }
                .id(item.id)
            }
        }
        .padding(10)
    }

    // MARK: - List Layout (Pinned & All Category Tabs)

    private var listContent: some View {
        LazyVStack(spacing: 9) {
            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                PasteNowListCardView(
                    item: item,
                    appIcon: store.appIcon(for: item.sourceBundleID),
                    thumbnail: item.isImage ? store.image(for: item) : nil,
                    richAttributedPreview: (item.isRichText && !item.isLink) ? store.cardAttributedPreview(for: item) : nil,
                    shortcutNumber: index < 9 ? index + 1 : nil,
                    dateText: formattedDate(for: item.copiedAt),
                    fontScale: fontScale,
                    accentColor: accentColor,
                    cardTintColor: store.settings.theme.cardTintColor,
                    isActive: viewModel.activeItemID == item.id,
                    isHovered: viewModel.hoveredItemID == item.id,
                    isCopied: viewModel.copiedItemID == item.id,
                    onTap: {
                        let optionHeld = NSApp.currentEvent?.modifierFlags.contains(.option) == true
                        onSelectItem(item, optionHeld)
                    },
                    onPin: {
                        store.togglePin(item)
                    },
                    onHoverChange: { hovering in
                        if hovering {
                            viewModel.hoveredItemID = item.id
                            viewModel.activeItemID = item.id
                        } else if viewModel.hoveredItemID == item.id {
                            viewModel.hoveredItemID = nil
                        }
                    }
                )
                .contextMenu { cardContextMenu(for: item) }
                .id(item.id)
            }
        }
        .padding(12)
    }

    // MARK: - Top Toolbar

    private var topToolbar: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.isPinnedOpen.toggle()
            } label: {
                Image(systemName: viewModel.isPinnedOpen ? "pin.fill" : "pin")
                    .font(.system(size: 16 * fontScale, weight: .medium))
                    .foregroundColor(viewModel.isPinnedOpen ? accentColor : .secondary)
                    .rotationEffect(.degrees(viewModel.isPinnedOpen ? 0 : 45))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(viewModel.isPinnedOpen ? accentColor.opacity(0.16) : Color.clear)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(viewModel.isPinnedOpen ? "Unpin dropdown (auto-hide on click outside)" : "Keep dropdown open")

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14 * fontScale, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("Type to Search...", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14.5 * fontScale))
                    .focused($isSearchFocused)

                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14 * fontScale))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color(NSColor.textBackgroundColor).opacity(DesignMetrics.usesLiquidGlass ? 0.65 : 0.85))
            )
            .overlay(
                Capsule()
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16 * fontScale, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Category Tab Strip

    private var categoryTabStrip: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    tabPill(title: "All", symbol: nil, isActive: viewModel.selectedTab == .all, tint: accentColor) {
                        viewModel.selectedTab = .all
                    }

                    tabPill(
                        title: nil,
                        symbol: "pin.fill",
                        isActive: viewModel.selectedTab == .pinned,
                        tint: .orange
                    ) {
                        viewModel.selectedTab = .pinned
                    }
                    .help("Pinned clips")

                    ForEach(store.categories) { category in
                        tabPill(
                            title: category.name,
                            symbol: nil,
                            isActive: viewModel.selectedTab == .category(category.id),
                            tint: category.color.swiftUIColor
                        ) {
                            viewModel.selectedTab = .category(category.id)
                        }
                    }
                }
                .padding(.vertical, 2)
                .animation(DesignMetrics.gentleEase(reduceMotion: reduceMotion), value: viewModel.selectedTab)
            }

            Button {
                viewModel.newCategoryDraft = CategoryEditorDraft(existingCategory: nil)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15 * fontScale, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Add new category")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func tabPill(
        title: String?,
        symbol: String?,
        isActive: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 13 * fontScale, weight: .semibold))
                        .foregroundColor(isActive ? tint : .secondary)
                }
                if let title {
                    Text(title)
                        .font(.system(size: 13.5 * fontScale, weight: isActive ? .semibold : .medium))
                        .foregroundColor(isActive ? tint : .primary.opacity(0.78))
                }
            }
            .padding(.horizontal, title == nil ? 11 : 13)
            .padding(.vertical, 5.5)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.18))
                        .matchedGeometryEffect(id: "quickGridTabPill", in: tabNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty View

    private var emptyView: some View {
        VStack(spacing: 11) {
            Image(systemName: store.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 32 * fontScale, weight: .light))
                .foregroundColor(.secondary.opacity(0.75))
            Text(store.items.isEmpty ? "No copied items yet" : "No matching clips")
                .font(.system(size: 14.5 * fontScale, weight: .semibold))
            Text(store.items.isEmpty
                 ? "Copy text, code, links, or images with ⌘C and they'll appear here as cards."
                 : "Try a different search term or switch categories.")
                .font(.system(size: 12.5 * fontScale))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button(action: onOpenFullPanel) {
                Image(systemName: viewModel.selectedTab.isGridLayout ? "square.grid.2x2" : "list.bullet.rectangle")
                    .font(.system(size: 15 * fontScale, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open Full ClipShelf Window (\(store.settings.hotkeyPreset.displayLabel))")

            Spacer()

            HStack(spacing: 5) {
                if store.isPaused {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 12 * fontScale))
                        .foregroundColor(.orange)
                }
                Text("\(visibleItems.count) item\(visibleItems.count == 1 ? "" : "s")")
                    .font(.system(size: 12.5 * fontScale, weight: .medium))
                    .foregroundColor(store.isPaused ? .orange : .secondary)
                    .clipNumericTransition()
            }

            Spacer()

            HStack(spacing: 6) {
                Button {
                    store.isPaused.toggle()
                } label: {
                    Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11.5 * fontScale))
                        .foregroundColor(store.isPaused ? .orange : .secondary)
                        .frame(width: 24, height: 24)
                        .clipSymbolReplaceTransition()
                }
                .buttonStyle(.plain)
                .help(store.isPaused ? "Resume capture" : "Pause capture")

                Button(action: onQuit) {
                    Image(systemName: "power")
                        .font(.system(size: 11.5 * fontScale))
                        .foregroundColor(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .help("Quit ClipShelf")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func cardContextMenu(for item: ClipItem) -> some View {
        Button {
            onSelectItem(item, false)
        } label: {
            Label(item.isImage ? "Copy Image" : (item.isRichText ? "Copy with Formatting" : "Copy"), systemImage: "doc.on.clipboard")
        }

        if item.isRichText {
            Button {
                onSelectItem(item, true)
            } label: {
                Label("Copy Plain Text", systemImage: "textformat.abc")
            }
        }

        Divider()

        Button {
            store.togglePin(item)
        } label: {
            Label(item.isPinned ? "Unpin" : "Pin Clip", systemImage: item.isPinned ? "pin.slash" : "pin")
        }

        Menu {
            Button {
                store.setCategory(nil, for: item)
            } label: {
                Label("None", systemImage: item.categoryID == nil ? "checkmark.circle.fill" : "circle")
            }
            Divider()
            ForEach(store.categories) { cat in
                Button {
                    store.setCategory(cat.id, for: item)
                } label: {
                    Label(cat.name, systemImage: item.categoryID == cat.id ? "checkmark.circle.fill" : cat.symbolName)
                }
            }
            Divider()
            Button {
                viewModel.newCategoryDraft = CategoryEditorDraft(existingCategory: nil)
            } label: {
                Label("New Category…", systemImage: "plus")
            }
        } label: {
            Label("Category", systemImage: "folder")
        }

        Button {
            viewModel.editingDraft = ClipEditDraft(item: item)
        } label: {
            Label("Edit…", systemImage: "pencil")
        }

        if item.isImage {
            Divider()
            Button {
                store.openImageInPreview(item)
            } label: {
                Label("Open in Preview", systemImage: "eye")
            }
            Button {
                store.saveImageAs(item)
            } label: {
                Label("Save Image As…", systemImage: "square.and.arrow.down")
            }
        } else if item.isLink, let url = URL(string: item.trimmedText) {
            Divider()
            Button {
                NSWorkspace.shared.open(url)
            } label: {
                Label("Open Link", systemImage: "safari")
            }
        }

        Divider()

        Button(role: .destructive) {
            store.delete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

// MARK: - 1. Horizontal List Card View (Pinned & All Category Tabs)

private struct PasteNowListCardView: View {
    let item: ClipItem
    let appIcon: NSImage?
    let thumbnail: NSImage?
    let richAttributedPreview: AttributedString?
    let shortcutNumber: Int?
    let dateText: String
    let fontScale: CGFloat
    let accentColor: Color
    let cardTintColor: Color
    let isActive: Bool
    let isHovered: Bool
    let isCopied: Bool
    let onTap: () -> Void
    let onPin: () -> Void
    let onHoverChange: (Bool) -> Void

    private var customBgColor: Color? {
        guard let hex = item.cardBackgroundHex else { return nil }
        return CardColorParser.parse(hex)?.color
    }

    private var isDarkCard: Bool {
        guard let hex = item.cardBackgroundHex, let p = CardColorParser.parse(hex) else { return false }
        return ((0.299 * p.r) + (0.587 * p.g) + (0.114 * p.b)) < 0.50
    }

    private var secondaryColor: Color {
        isDarkCard ? Color.white.opacity(0.68) : Color.primary.opacity(0.45)
    }

    private var borderColor: Color {
        if isCopied { return .green }
        if isActive { return accentColor }
        if isHovered { return accentColor.opacity(0.55) }
        return Color.primary.opacity(0.10)
    }

    private var borderWidth: CGFloat {
        (isCopied || isActive) ? 2.0 : (isHovered ? 1.4 : 0.8)
    }

    private var primaryTitle: String {
        if let label = item.customLabel, !label.isEmpty {
            return String(label.prefix(160))
        }
        if item.isImage {
            return item.formattedImageDimensions.map { "Image (\($0))" } ?? "Copied Image"
        }
        if item.isLink, let url = URL(string: item.trimmedText), let host = url.host, !host.isEmpty {
            return host.replacingOccurrences(of: "www.", with: "")
        }
        let firstLine = item.text
            .prefix(240)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { !$0.isEmpty }) ?? item.previewTitle
        return String(firstLine.prefix(160))
    }

    private var safeBodyPreview: String {
        let trimmed = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 320 {
            return trimmed
        }
        return String(trimmed.prefix(320)) + "…"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        ZStack {
            if let customBgColor {
                customBgColor
            } else {
                cardTintColor
            }

            HStack(alignment: .center, spacing: 11) {
                // Left: source app icon (or thumbnail for image clips)
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 46, height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                        )
                } else if let appIcon {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 40, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(accentColor.opacity(0.14))
                        Image(systemName: item.isLink ? "link" : (item.isRichText ? "textformat" : "doc.text"))
                            .font(.system(size: 18 * fontScale, weight: .semibold))
                            .foregroundColor(accentColor)
                    }
                    .frame(width: 40, height: 40)
                }

                // Right: bold title + date, 2-line preview, shortcut badge
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 6) {
                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10.5 * fontScale))
                                .foregroundColor(.orange)
                        }

                        Text(primaryTitle)
                            .font(.system(size: 14 * fontScale, weight: .bold))
                            .foregroundColor(isDarkCard ? .white : .primary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 6)

                        if isHovered {
                            Button(action: onPin) {
                                Image(systemName: item.isPinned ? "pin.slash" : "pin")
                                    .font(.system(size: 11 * fontScale, weight: .semibold))
                                    .foregroundColor(secondaryColor)
                            }
                            .buttonStyle(.plain)
                            .help(item.isPinned ? "Unpin" : "Pin clip")
                        }

                        Text(dateText)
                            .font(.system(size: 12 * fontScale, weight: .medium))
                            .foregroundColor(secondaryColor)
                    }

                    HStack(alignment: .bottom, spacing: 8) {
                        if item.isImage {
                            Text(item.sourceAppName ?? "Copied Image")
                                .font(.system(size: 12.5 * fontScale))
                                .foregroundColor(secondaryColor)
                                .lineLimit(1)
                        } else if let richAttributedPreview {
                            Text(richAttributedPreview)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            Text(safeBodyPreview)
                                .font(.system(size: 13 * fontScale))
                                .foregroundColor(item.isLink
                                                 ? (isDarkCard ? Color.cyan.opacity(0.92) : accentColor.opacity(0.90))
                                                 : (isDarkCard ? Color.white.opacity(0.86) : .primary.opacity(0.84)))
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        if let shortcutNumber {
                            Text("⌘\(shortcutNumber)")
                                .font(.system(size: 12 * fontScale, weight: .semibold, design: .rounded))
                                .foregroundColor(isDarkCard ? Color.white.opacity(0.90) : .primary.opacity(0.76))
                                .fixedSize()
                        }
                    }
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)

            if isCopied {
                shape.fill(Color.green.opacity(0.18))
                ZStack {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 28, height: 28)
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
            }
        }
        .clipShape(shape)
        .overlay(
            shape.stroke(borderColor, lineWidth: borderWidth)
        )
        .contentShape(shape)
        .onHover(perform: onHoverChange)
        .onTapGesture(perform: onTap)
    }
}

// MARK: - 2. Square 2-Column Grid Card View (All Tab Only — 4 Rows Visible)

private struct PasteNowGridCardView: View {
    let item: ClipItem
    let category: ClipCategory?
    let appIcon: NSImage?
    let thumbnail: NSImage?
    let richAttributedPreview: AttributedString?
    let shortcutNumber: Int?
    let timeText: String
    let fontScale: CGFloat
    let cardHeight: CGFloat
    let accentColor: Color
    let cardTintColor: Color
    let isActive: Bool
    let isHovered: Bool
    let isCopied: Bool
    let onTap: () -> Void
    let onPin: () -> Void
    let onHoverChange: (Bool) -> Void

    private var customBgColor: Color? {
        guard let hex = item.cardBackgroundHex else { return nil }
        return CardColorParser.parse(hex)?.color
    }

    private var isDarkCard: Bool {
        if item.isImage { return true }
        guard let hex = item.cardBackgroundHex, let p = CardColorParser.parse(hex) else { return false }
        return ((0.299 * p.r) + (0.587 * p.g) + (0.114 * p.b)) < 0.50
    }

    private var chromeTextColor: Color {
        if item.isImage { return Color.white.opacity(0.92) }
        return isDarkCard ? Color.white.opacity(0.75) : Color.primary.opacity(0.48)
    }

    private var shortcutColor: Color {
        if item.isImage { return Color.white.opacity(0.95) }
        return isDarkCard ? Color.white.opacity(0.92) : Color.primary.opacity(0.76)
    }

    private var borderColor: Color {
        if isCopied { return .green }
        if isActive { return accentColor }
        if isHovered { return accentColor.opacity(0.55) }
        return Color.primary.opacity(isDarkCard ? 0.14 : 0.08)
    }

    private var borderWidth: CGFloat {
        (isCopied || isActive) ? 2.0 : (isHovered ? 1.4 : 0.8)
    }

    private var safeBodyPreview: String {
        let trimmed = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 320 {
            return trimmed
        }
        return String(trimmed.prefix(320)) + "…"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        ZStack {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(
                        LinearGradient(
                            colors: [Color.black.opacity(0.45), Color.clear, Color.black.opacity(0.55)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            } else if let customBgColor {
                customBgColor
            } else {
                cardTintColor
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if let appIcon {
                        Image(nsImage: appIcon)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 18, height: 18)
                            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                    } else if let category {
                        Circle()
                            .fill(category.color.swiftUIColor)
                            .frame(width: 8, height: 8)
                    }

                    if item.isPinned || isHovered {
                        Button(action: onPin) {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 11 * fontScale, weight: .semibold))
                                .foregroundColor(item.isPinned ? .orange : chromeTextColor)
                        }
                        .buttonStyle(.plain)
                        .help(item.isPinned ? "Unpin" : "Pin clip")
                    }

                    Spacer()

                    Text(timeText)
                        .font(.system(size: 11.5 * fontScale, weight: .medium))
                        .foregroundColor(chromeTextColor)
                }

                if item.isImage {
                    Spacer()
                } else if let richAttributedPreview {
                    Text(richAttributedPreview)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    Text(safeBodyPreview)
                        .font(item.looksLikeCode
                              ? .system(size: 12.8 * fontScale, design: .monospaced)
                              : .system(size: 13.5 * fontScale))
                        .foregroundColor(isDarkCard ? Color.white.opacity(0.94) : .primary.opacity(0.90))
                        .lineSpacing(1.5)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                HStack(alignment: .center) {
                    if item.isImage, let dims = item.formattedImageDimensions {
                        Text(dims)
                            .font(.system(size: 10.5 * fontScale, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.90))
                    } else if let label = item.customLabel, !label.isEmpty {
                        Text(label)
                            .font(.system(size: 10.5 * fontScale, weight: .semibold))
                            .foregroundColor(chromeTextColor)
                            .lineLimit(1)
                    } else if item.isRichText {
                        Text("Aa")
                            .font(.system(size: 11 * fontScale, weight: .bold))
                            .foregroundColor(chromeTextColor)
                    } else if item.isLink {
                        Image(systemName: "link")
                            .font(.system(size: 11 * fontScale, weight: .semibold))
                            .foregroundColor(chromeTextColor)
                    }

                    Spacer()

                    if let shortcutNumber {
                        Text("⌘\(shortcutNumber)")
                            .font(.system(size: 12.5 * fontScale, weight: .semibold, design: .rounded))
                            .foregroundColor(shortcutColor)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)

            if isCopied {
                shape.fill(Color.green.opacity(0.18))
                ZStack {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 32, height: 32)
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                }
            }
        }
        .frame(height: cardHeight)
        .clipShape(shape)
        .overlay(
            shape.stroke(borderColor, lineWidth: borderWidth)
        )
        .contentShape(shape)
        .onHover(perform: onHoverChange)
        .onTapGesture(perform: onTap)
    }
}

private enum CardColorParser {
    static func parse(_ hex: String) -> (color: Color, r: Double, g: Double, b: Double)? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (Color(red: r, green: g, blue: b), r, g, b)
    }
}
