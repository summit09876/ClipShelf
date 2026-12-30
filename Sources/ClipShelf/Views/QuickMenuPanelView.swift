import AppKit
import SwiftUI

enum QuickMenuTab: Equatable, Hashable {
    case all
    case pinned
    case category(String)
}

@MainActor
final class QuickMenuViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var selectedTab: QuickMenuTab = .all
    @Published var isPinnedOpen: Bool = false
    @Published var cardsRevealed: Bool = false
    @Published var activeItemID: UUID?
    @Published var hoveredItemID: UUID?
    @Published var copiedItemID: UUID?
    @Published var pressedItemID: UUID?
    @Published var openSessionID: Int = 0
    @Published var focusSearchTrigger: Int = 0
    @Published var newCategoryDraft: CategoryEditorDraft?
    @Published var editingDraft: ClipEditDraft?

    var isPresentingModalSheet: Bool {
        newCategoryDraft != nil || editingDraft != nil
    }

    func prepareForOpen(firstItemID: UUID?) {
        cardsRevealed = false
        copiedItemID = nil
        pressedItemID = nil
        hoveredItemID = nil
        activeItemID = firstItemID
        openSessionID += 1
        focusSearchTrigger += 1
    }

    func revealCards(reduceMotion: Bool) {
        if reduceMotion {
            cardsRevealed = true
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { [weak self] in
            self?.cardsRevealed = true
        }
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

    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabNamespace

    private let columns: [GridItem] = [
        GridItem(.flexible(minimum: 150), spacing: 12),
        GridItem(.flexible(minimum: 150), spacing: 12)
    ]

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private var visibleItems: [ClipItem] {
        viewModel.filteredItems(from: store)
    }

    var body: some View {
        ZStack {
            PanelBackdropView()

            VStack(spacing: 0) {
                topToolbar
                categoryTabStrip
                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.18 : 0.30)

                if visibleItems.isEmpty {
                    emptyView
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                                    PasteNowCardView(
                                        item: item,
                                        category: store.category(for: item.categoryID),
                                        thumbnail: item.isImage ? store.image(for: item) : nil,
                                        richAttributedPreview: item.isRichText ? cardAttributedPreview(for: item) : nil,
                                        shortcutNumber: index < 9 ? index + 1 : nil,
                                        timeText: Self.timeFormatter.string(from: item.copiedAt),
                                        isActive: viewModel.activeItemID == item.id,
                                        isHovered: viewModel.hoveredItemID == item.id,
                                        isCopied: viewModel.copiedItemID == item.id,
                                        isPressed: viewModel.pressedItemID == item.id,
                                        reduceMotion: reduceMotion,
                                        onTap: {
                                            let optionHeld = NSApp.currentEvent?.modifierFlags.contains(.option) == true
                                            onSelectItem(item, optionHeld)
                                        },
                                        onPin: {
                                            withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                                store.togglePin(item)
                                            }
                                        },
                                        onHoverChange: { hovering in
                                            if hovering {
                                                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                                    viewModel.hoveredItemID = item.id
                                                    viewModel.activeItemID = item.id
                                                }
                                            } else if viewModel.hoveredItemID == item.id {
                                                viewModel.hoveredItemID = nil
                                            }
                                        }
                                    )
                                    .contextMenu {
                                        cardContextMenu(for: item)
                                    }
                                    .id(item.id)
                                    .opacity((viewModel.cardsRevealed || reduceMotion) ? 1.0 : 0.0)
                                    .offset(y: (viewModel.cardsRevealed || reduceMotion) ? 0 : 12)
                                    .scaleEffect((viewModel.cardsRevealed || reduceMotion) ? 1.0 : 0.94)
                                    .animation(
                                        DesignMetrics.cascadeSpring(index: index, reduceMotion: reduceMotion),
                                        value: viewModel.cardsRevealed
                                    )
                                }
                            }
                            .padding(12)
                        }
                        .clipSoftScrollEdge()
                        .onChange(of: viewModel.activeItemID) { newID in
                            if let newID {
                                withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                                    proxy.scrollTo(newID, anchor: .center)
                                }
                            }
                        }
                    }
                }

                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.18 : 0.30)
                bottomBar
            }
        }
        .frame(width: DesignMetrics.quickMenuWidth, height: 616)
        .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.quickMenuCornerRadius, style: .continuous))
        .clipSpecularBorder(cornerRadius: DesignMetrics.quickMenuCornerRadius)
        .onAppear {
            viewModel.revealCards(reduceMotion: reduceMotion)
        }
        .onChange(of: viewModel.openSessionID) { _ in
            viewModel.revealCards(reduceMotion: reduceMotion)
        }
        .onChange(of: viewModel.focusSearchTrigger) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isSearchFocused = true
            }
        }
        .onChange(of: viewModel.searchText) { _ in
            viewModel.activeItemID = visibleItems.first?.id
        }
        .onChange(of: viewModel.selectedTab) { _ in
            withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                viewModel.activeItemID = visibleItems.first?.id
            }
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

    // MARK: - Top Toolbar

    private var topToolbar: some View {
        HStack(spacing: 10) {
            // Pin-open toggle (keeps dropdown open while copying multiple clips)
            Button {
                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                    viewModel.isPinnedOpen.toggle()
                }
            } label: {
                Image(systemName: viewModel.isPinnedOpen ? "pin.fill" : "pin")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(viewModel.isPinnedOpen ? .purple : .secondary)
                    .rotationEffect(.degrees(viewModel.isPinnedOpen ? 0 : 45))
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(viewModel.isPinnedOpen ? Color.purple.opacity(0.16) : Color.clear)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(viewModel.isPinnedOpen ? "Unpin dropdown (auto-hide on click outside)" : "Keep dropdown open")

            // Rounded search bar
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.secondary)

                TextField("Type to Search...", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isSearchFocused)

                if !viewModel.searchText.isEmpty {
                    Button {
                        withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                            viewModel.searchText = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Color(NSColor.textBackgroundColor).opacity(DesignMetrics.usesLiquidGlass ? 0.65 : 0.85))
            )
            .overlay(
                Capsule()
                    .stroke(Color.primary.opacity(0.12), lineWidth: 1)
            )

            // Settings button
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Settings (⌘,)")
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 7)
    }

    // MARK: - Category Tab Strip

    private var categoryTabStrip: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    tabPill(title: "All", symbol: nil, isActive: viewModel.selectedTab == .all, tint: .purple) {
                        withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                            viewModel.selectedTab = .all
                        }
                    }

                    tabPill(
                        title: nil,
                        symbol: "pin.fill",
                        isActive: viewModel.selectedTab == .pinned,
                        tint: .orange
                    ) {
                        withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                            viewModel.selectedTab = .pinned
                        }
                    }
                    .help("Pinned clips")

                    ForEach(store.categories) { category in
                        tabPill(
                            title: category.name,
                            symbol: nil,
                            isActive: viewModel.selectedTab == .category(category.id),
                            tint: category.color.swiftUIColor
                        ) {
                            withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                                viewModel.selectedTab = .category(category.id)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            Button {
                viewModel.newCategoryDraft = CategoryEditorDraft(existingCategory: nil)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Add new category")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 7)
    }

    private func tabPill(
        title: String?,
        symbol: String?,
        isActive: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(isActive ? tint : .secondary)
                }
                if let title {
                    Text(title)
                        .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                        .foregroundColor(isActive ? tint : .primary.opacity(0.76))
                }
            }
            .padding(.horizontal, title == nil ? 9 : 11)
            .padding(.vertical, 4)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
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
        VStack(spacing: 10) {
            Image(systemName: store.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(.secondary.opacity(0.75))
            Text(store.items.isEmpty ? "No copied items yet" : "No matching clips")
                .font(.system(size: 13.5, weight: .semibold))
            Text(store.items.isEmpty
                 ? "Copy text, code, links, or images with ⌘C and they'll appear here as cards."
                 : "Try a different search term or switch categories.")
                .font(.system(size: 11.5))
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
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open Full ClipShelf Window (\(store.settings.hotkeyPreset.displayLabel))")

            Spacer()

            HStack(spacing: 5) {
                if store.isPaused {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                }
                Text("\(store.items.count) item\(store.items.count == 1 ? "" : "s")")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(store.isPaused ? .orange : .secondary)
                    .clipNumericTransition()
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                        store.isPaused.toggle()
                    }
                } label: {
                    Image(systemName: store.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 10.5))
                        .foregroundColor(store.isPaused ? .orange : .secondary)
                        .frame(width: 22, height: 22)
                        .clipSymbolReplaceTransition()
                }
                .buttonStyle(.plain)
                .help(store.isPaused ? "Resume capture" : "Pause capture")

                Button(action: onQuit) {
                    Image(systemName: "power")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Quit ClipShelf")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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

    // MARK: - Rich Text Card Preview Conversion

    private func cardAttributedPreview(for item: ClipItem) -> AttributedString? {
        guard let nsAttr = store.attributedString(for: item), nsAttr.length > 0 else {
            return nil
        }

        let maxLen = 220
        let slice = nsAttr.attributedSubstring(from: NSRange(location: 0, length: min(nsAttr.length, maxLen)))
        var result = AttributedString(slice.string)

        slice.enumerateAttributes(in: NSRange(location: 0, length: slice.length), options: []) { attrs, nsRange, _ in
            guard let stringRange = Range(nsRange, in: slice.string),
                  let lower = AttributedString.Index(stringRange.lowerBound, within: result),
                  let upper = AttributedString.Index(stringRange.upperBound, within: result) else {
                return
            }
            let attrRange = lower..<upper
            if let nsFont = attrs[.font] as? NSFont {
                let traits = nsFont.fontDescriptor.symbolicTraits
                let isMono = traits.contains(.monoSpace)
                let isBold = traits.contains(.bold)
                let isItalic = traits.contains(.italic)
                var font = Font.system(
                    size: isMono ? 11.5 : 12.2,
                    weight: isBold ? .semibold : .regular,
                    design: isMono ? .monospaced : .default
                )
                if isItalic { font = font.italic() }
                result[attrRange].font = font
            }
            if let nsColor = attrs[.foregroundColor] as? NSColor,
               let rgb = nsColor.usingColorSpace(.sRGB),
               rgb.alphaComponent > 0.12 {
                result[attrRange].foregroundColor = Color(nsColor: rgb)
            }
        }
        return result
    }
}

// MARK: - PasteNow-Style Square Card

private struct PasteNowCardView: View {
    let item: ClipItem
    let category: ClipCategory?
    let thumbnail: NSImage?
    let richAttributedPreview: AttributedString?
    let shortcutNumber: Int?
    let timeText: String
    let isActive: Bool
    let isHovered: Bool
    let isCopied: Bool
    let isPressed: Bool
    let reduceMotion: Bool
    let onTap: () -> Void
    let onPin: () -> Void
    let onHoverChange: (Bool) -> Void

    private var customBgColor: Color? {
        guard let hex = item.cardBackgroundHex else { return nil }
        return Self.parseHexColor(hex)?.color
    }

    private var isDarkCard: Bool {
        if item.isImage { return true }
        guard let hex = item.cardBackgroundHex, let parsed = Self.parseHexColor(hex) else {
            return false
        }
        // Perceived luminance (Rec. 601)
        let lum = (0.299 * parsed.r) + (0.587 * parsed.g) + (0.114 * parsed.b)
        return lum < 0.50
    }

    private var chromeTextColor: Color {
        if item.isImage { return Color.white.opacity(0.92) }
        return isDarkCard ? Color.white.opacity(0.72) : Color.primary.opacity(0.45)
    }

    private var shortcutColor: Color {
        if item.isImage { return Color.white.opacity(0.95) }
        return isDarkCard ? Color.white.opacity(0.90) : Color.primary.opacity(0.72)
    }

    private var borderStrokeColor: Color {
        if isCopied { return .green }
        if isActive { return .purple }
        if isHovered { return Color.purple.opacity(0.55) }
        return Color.primary.opacity(isDarkCard ? 0.14 : 0.08)
    }

    private var borderWidth: CGFloat {
        (isCopied || isActive) ? 2.0 : (isHovered ? 1.4 : 0.8)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)

        ZStack {
            // Card background (image / exact copied color / frosted neutral)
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
                Color(NSColor.controlBackgroundColor).opacity(0.68)
            }

            // Card foreground layout
            VStack(alignment: .leading, spacing: 6) {
                // Top row: Pin indicator / hover button + timestamp
                HStack {
                    if item.isPinned || isHovered {
                        Button(action: onPin) {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(item.isPinned ? .orange : chromeTextColor)
                                .padding(4)
                                .background(
                                    Circle()
                                        .fill(item.isImage ? Color.black.opacity(0.35) : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(item.isPinned ? "Unpin" : "Pin clip")
                    } else if let category {
                        Circle()
                            .fill(category.color.swiftUIColor)
                            .frame(width: 7, height: 7)
                    }

                    Spacer()

                    Text(timeText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(chromeTextColor)
                }

                // Main text preview
                if item.isImage {
                    Spacer()
                } else if let richAttributedPreview {
                    Text(richAttributedPreview)
                        .lineLimit(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(item.looksLikeCode
                              ? .system(size: 11.5, design: .monospaced)
                              : .system(size: 12.2))
                        .foregroundColor(isDarkCard ? Color.white.opacity(0.92) : .primary.opacity(0.88))
                        .lineSpacing(1.5)
                        .lineLimit(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                // Bottom row: subtle type badge + ⌘1–⌘9 shortcut
                HStack(alignment: .center) {
                    if item.isImage, let dims = item.formattedImageDimensions {
                        Text(dims)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Color.white.opacity(0.88))
                    } else if let label = item.customLabel, !label.isEmpty {
                        Text(label)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(chromeTextColor)
                            .lineLimit(1)
                    } else if item.isRichText {
                        Text("Aa")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(chromeTextColor)
                    } else if item.isLink {
                        Image(systemName: "link")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(chromeTextColor)
                    }

                    Spacer()

                    if let shortcutNumber {
                        Text("⌘\(shortcutNumber)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(shortcutColor)
                    }
                }
            }
            .padding(11)

            // Instant copied confirmation overlay
            if isCopied {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Color.green.opacity(0.18))
                ZStack {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 34, height: 34)
                        .shadow(color: Color.green.opacity(0.45), radius: 8)
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .transition(.scale(scale: 0.65).combined(with: .opacity))
            }
        }
        .frame(height: 156)
        .clipShape(shape)
        .overlay(
            shape.stroke(borderStrokeColor, lineWidth: borderWidth)
        )
        .shadow(
            color: isActive ? Color.purple.opacity(0.28) : Color.black.opacity(0.10),
            radius: isActive ? 10 : 4,
            y: isActive ? 3 : 1
        )
        .scaleEffect(isPressed && !reduceMotion ? 0.955 : (isHovered && !reduceMotion ? 1.018 : 1.0))
        .contentShape(shape)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: isHovered)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: isPressed)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: isCopied)
        .animation(DesignMetrics.gentleEase(reduceMotion: reduceMotion), value: isActive)
        .onHover(perform: onHoverChange)
        .onTapGesture(perform: onTap)
    }

    private static func parseHexColor(_ hex: String) -> (color: Color, r: Double, g: Double, b: Double)? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (Color(red: r, green: g, blue: b), r, g, b)
    }
}
