import AppKit
import SwiftUI

@MainActor
final class PanelViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var selectedFilter: ClipFilter = .all
    @Published var selectedCategoryID: String? = nil
    @Published var selectedItemID: UUID?
    @Published var editingDraft: ClipEditDraft?
    @Published var newCategoryDraft: CategoryEditorDraft?
    @Published var copiedFeedbackID: UUID?
    @Published var pinBounceTrigger: Int = 0
    @Published var hoveredItemID: UUID?
    @Published var focusSearchTrigger: Int = 0
    @Published var accessibilityGranted: Bool = PasteHelper.isAccessibilityGranted(prompt: false)
    @Published var openAnimationCounter: Int = 0
    @Published var listRowsRevealed: Bool = false

    var isPresentingModalSheet: Bool {
        editingDraft != nil || newCategoryDraft != nil
    }

    func refreshAccessibility() {
        accessibilityGranted = PasteHelper.isAccessibilityGranted(prompt: false)
    }

    func resetForOpen(items: [ClipItem]) {
        refreshAccessibility()
        if let first = items.first, selectedItemID == nil || !items.contains(where: { $0.id == selectedItemID }) {
            selectedItemID = first.id
        }
        hoveredItemID = nil
        listRowsRevealed = false
        focusSearchTrigger += 1
        openAnimationCounter += 1
    }

    func reconcileSelection(with visibleItems: [ClipItem]) {
        if let current = selectedItemID, visibleItems.contains(where: { $0.id == current }) {
            return
        }
        selectedItemID = visibleItems.first?.id
    }

    func moveSelection(delta: Int, in visibleItems: [ClipItem]) {
        guard !visibleItems.isEmpty else {
            selectedItemID = nil
            return
        }
        guard let currentID = selectedItemID,
              let index = visibleItems.firstIndex(where: { $0.id == currentID }) else {
            selectedItemID = visibleItems.first?.id
            return
        }
        let nextIndex = max(0, min(visibleItems.count - 1, index + delta))
        selectedItemID = visibleItems[nextIndex].id
    }
}

struct ClipboardPanelView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var viewModel: PanelViewModel

    let onPasteItem: (ClipItem, Bool) -> Void
    let onCopyItem: (ClipItem, Bool) -> Void
    let onOpenSettings: () -> Void
    let onClose: () -> Void

    @FocusState private var isSearchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @Namespace private var rowHighlightNamespace

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private static let detailDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private var visibleItems: [ClipItem] {
        store.filteredItems(
            search: viewModel.searchText,
            filter: viewModel.selectedFilter,
            categoryID: viewModel.selectedCategoryID
        )
    }

    private var selectedItem: ClipItem? {
        if let id = viewModel.selectedItemID, let match = visibleItems.first(where: { $0.id == id }) {
            return match
        }
        return visibleItems.first
    }

    private var canAutoPaste: Bool {
        store.settings.autoPasteOnSelect && viewModel.accessibilityGranted
    }

    private var fontScale: CGFloat {
        CGFloat(store.settings.fontScale)
    }

    private var accentColor: Color {
        store.settings.accentTheme.swiftUIColor
    }

    private var panelWidth: CGFloat {
        CGFloat(store.settings.panelWidth)
    }

    private var panelHeight: CGFloat {
        CGFloat(store.settings.panelHeight)
    }

    private var listPaneWidth: CGFloat {
        round(max(290, min(460, panelWidth * 0.395)))
    }

    var body: some View {
        ZStack {
            PanelBackdropView(theme: store.settings.theme)

            VStack(spacing: 0) {
                headerBar
                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.22 : 0.45)
                searchAndFilterBar
                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.18 : 0.35)

                HStack(spacing: 0) {
                    clipListPane
                        .frame(width: listPaneWidth)
                    Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.20 : 0.45)
                    previewPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Divider().opacity(DesignMetrics.usesLiquidGlass ? 0.20 : 0.45)
                footerBar
            }

            if let toast = store.toastMessage {
                VStack {
                    Spacer()
                    ToastPillView(message: toast, iconName: toastIcon(for: toast))
                        .padding(.bottom, 44)
                }
                .allowsHitTesting(false)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .scale(scale: 0.90).combined(with: .move(edge: .bottom)).combined(with: .opacity),
                    removal: .opacity.combined(with: .scale(scale: 0.96))
                ))
            }
        }
        .frame(width: panelWidth, height: panelHeight)
        .clipShape(RoundedRectangle(cornerRadius: DesignMetrics.panelCornerRadius, style: .continuous))
        .clipSpecularBorder(cornerRadius: DesignMetrics.panelCornerRadius)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .tint(accentColor)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: store.toastMessage)
        .animation(DesignMetrics.snappySpring(reduceMotion: reduceMotion), value: store.isPaused)
        .onChange(of: viewModel.focusSearchTrigger) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isSearchFocused = true
            }
        }
        .onAppear {
            if reduceMotion {
                viewModel.listRowsRevealed = true
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    viewModel.listRowsRevealed = true
                }
            }
        }
        .onChange(of: viewModel.openAnimationCounter) { _ in
            if reduceMotion {
                viewModel.listRowsRevealed = true
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    viewModel.listRowsRevealed = true
                }
            }
        }
        .onChange(of: viewModel.searchText) { _ in
            withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                viewModel.reconcileSelection(with: visibleItems)
            }
        }
        .onChange(of: viewModel.selectedFilter) { _ in
            withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                viewModel.reconcileSelection(with: visibleItems)
            }
        }
        .onChange(of: viewModel.selectedCategoryID) { _ in
            withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                viewModel.reconcileSelection(with: visibleItems)
            }
        }
        .onChange(of: store.items.count) { _ in
            withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                viewModel.reconcileSelection(with: visibleItems)
            }
        }
        .onChange(of: store.categories.count) { _ in
            if let active = viewModel.selectedCategoryID,
               !store.categories.contains(where: { $0.id == active }) {
                viewModel.selectedCategoryID = nil
            }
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
    }

    private func toastIcon(for message: String) -> String {
        let lower = message.lowercased()
        if lower.contains("paused") { return "pause.circle.fill" }
        if lower.contains("resumed") { return "play.circle.fill" }
        if lower.contains("pinned") && !lower.contains("unpinned") { return "pin.fill" }
        if lower.contains("unpinned") { return "pin.slash.fill" }
        if lower.contains("deleted") || lower.contains("cleared") || lower.contains("removed") { return "trash.fill" }
        if lower.contains("export") { return "square.and.arrow.up.fill" }
        if lower.contains("image") { return "photo.fill" }
        if lower.contains("moved") || lower.contains("added") { return "folder.fill" }
        return "checkmark.circle.fill"
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(.white)
                    .clipSymbolBounce(value: viewModel.openAnimationCounter, enabled: !reduceMotion)
            }
            .frame(width: 28, height: 28)
            .shadow(color: Color.accentColor.opacity(0.28), radius: 5, y: 2)

            VStack(alignment: .leading, spacing: 0) {
                Text("ClipShelf")
                    .font(.system(size: 14, weight: .semibold))
                Text("\(store.items.count) saved · \(store.imageCount) img · \(store.richTextCount) styled")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .clipNumericTransition()
            }

            Spacer()

            ClipGlassContainer(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                            store.isPaused.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: store.isPaused ? "pause.fill" : "waveform")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(store.isPaused ? .orange : .green)
                                .clipSymbolReplaceTransition()
                                .clipSymbolPulse(isActive: !store.isPaused, enabled: !reduceMotion)
                            Text(store.isPaused ? "Paused" : "Listening")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                    .clipGlassButton(prominent: false, tint: store.isPaused ? .orange : .green)
                    .controlSize(.small)
                    .help(store.isPaused ? "Resume saving copied items" : "Pause saving copied items")

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 12.5))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .clipGlassButton()
                    .clipCircleButtonShape()
                    .controlSize(.small)
                    .help("Settings (⌘,)")

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .clipGlassButton()
                    .clipCircleButtonShape()
                    .controlSize(.small)
                    .help("Close (Esc)")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Search, Type Filters & Categories

    private var searchAndFilterBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 13.5, weight: .medium))

                TextField("Search text, images, fonts, categories, or apps…", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($isSearchFocused)

                if !viewModel.searchText.isEmpty {
                    Button {
                        withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                            viewModel.searchText = ""
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 13.5))
                    }
                    .buttonStyle(.plain)
                    .transition(.scale.combined(with: .opacity))
                }

                Text(store.settings.hotkeyPreset.displayLabel)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Color.primary.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .clipGlassSurface(
                in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                interactive: true
            )

            // Type filter pills
            ClipGlassContainer(spacing: 6) {
                HStack(spacing: 5) {
                    ForEach(ClipFilter.allCases) { filter in
                        let isActive = viewModel.selectedFilter == filter
                        Button {
                            withAnimation(DesignMetrics.morphSpring(reduceMotion: reduceMotion)) {
                                viewModel.selectedFilter = filter
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: filter.symbolName)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(filter.rawValue)
                                    .font(.system(size: 11, weight: .medium))
                                if filter == .pinned && store.pinnedCount > 0 {
                                    Text("\(store.pinnedCount)")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .clipNumericTransition()
                                        .opacity(isActive ? 0.94 : 0.65)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .foregroundColor(isActive ? (DesignMetrics.usesLiquidGlass ? .primary : .white) : .primary.opacity(0.82))
                            .background {
                                if isActive {
                                    MorphingFilterPill(namespace: filterNamespace, tint: .accentColor)
                                } else {
                                    Capsule()
                                        .fill(Color.primary.opacity(DesignMetrics.usesLiquidGlass ? 0.05 : 0.06))
                                }
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
            }

            // Category chip strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(
                        title: "All Categories",
                        symbol: "square.grid.2x2",
                        color: .secondary,
                        count: nil,
                        isSelected: viewModel.selectedCategoryID == nil
                    ) {
                        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                            viewModel.selectedCategoryID = nil
                        }
                    }

                    ForEach(store.categories) { category in
                        let count = store.itemCount(in: category.id)
                        categoryChip(
                            title: category.name,
                            symbol: category.symbolName,
                            color: category.color.swiftUIColor,
                            count: count > 0 ? count : nil,
                            isSelected: viewModel.selectedCategoryID == category.id
                        ) {
                            withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                viewModel.selectedCategoryID = (viewModel.selectedCategoryID == category.id) ? nil : category.id
                            }
                        }
                    }

                    Button {
                        viewModel.newCategoryDraft = CategoryEditorDraft(existingCategory: nil)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                            Text("New")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule()
                                .strokeBorder(Color.primary.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Create a custom category")
                }
                .padding(.vertical, 1)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    private func categoryChip(
        title: String,
        symbol: String,
        color: Color,
        count: Int?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(isSelected ? .white : color)
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .white : .primary.opacity(0.84))
                if let count {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(isSelected ? .white.opacity(0.9) : .secondary)
                        .clipNumericTransition()
                }
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3.5)
            .background(
                Capsule()
                    .fill(isSelected ? color : color.opacity(0.10))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - List Pane

    private var clipListPane: some View {
        Group {
            if visibleItems.isEmpty {
                emptyListView
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                                ClipRowView(
                                    item: item,
                                    category: store.category(for: item.categoryID),
                                    thumbnail: item.isImage ? store.image(for: item) : nil,
                                    shortcutNumber: index < 9 ? index + 1 : nil,
                                    isSelected: selectedItem?.id == item.id,
                                    isHovered: viewModel.hoveredItemID == item.id,
                                    showSourceApp: store.settings.showSourceApp,
                                    relativeTime: Self.relativeFormatter.localizedString(for: item.copiedAt, relativeTo: Date()),
                                    fontScale: fontScale,
                                    accentColor: accentColor,
                                    highlightNamespace: rowHighlightNamespace,
                                    reduceMotion: reduceMotion,
                                    onHoverChange: { hovering in
                                        if hovering {
                                            viewModel.hoveredItemID = item.id
                                        } else if viewModel.hoveredItemID == item.id {
                                            viewModel.hoveredItemID = nil
                                        }
                                    },
                                    onSelect: {
                                        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                            viewModel.selectedItemID = item.id
                                        }
                                    },
                                    onDoubleClick: {
                                        onPasteItem(item, false)
                                    },
                                    onPin: {
                                        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                            viewModel.pinBounceTrigger += 1
                                            store.togglePin(item)
                                        }
                                    },
                                    onDelete: {
                                        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                            store.delete(item)
                                        }
                                    }
                                )
                                .contextMenu {
                                    rowContextMenu(for: item)
                                }
                                .id(item.id)
                                .opacity((viewModel.listRowsRevealed || reduceMotion) ? 1.0 : 0.0)
                                .offset(y: (viewModel.listRowsRevealed || reduceMotion) ? 0 : -8)
                                .scaleEffect((viewModel.listRowsRevealed || reduceMotion) ? 1.0 : 0.97)
                                .animation(DesignMetrics.cascadeSpring(index: index, reduceMotion: reduceMotion), value: viewModel.listRowsRevealed)
                                .transition(.opacity.combined(with: .scale(scale: 0.96)).combined(with: .move(edge: .top)))
                            }
                        }
                        .padding(9)
                    }
                    .clipSoftScrollEdge()
                    .onChange(of: viewModel.selectedItemID) { newID in
                        if let newID {
                            withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                                proxy.scrollTo(newID, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rowContextMenu(for item: ClipItem) -> some View {
        Button {
            onPasteItem(item, false)
        } label: {
            Label(item.isImage ? "Paste Image" : (item.isRichText ? "Paste with Formatting" : "Paste"), systemImage: "doc.on.clipboard")
        }

        if item.isRichText {
            Button {
                onPasteItem(item, true)
            } label: {
                Label("Paste Plain Text", systemImage: "textformat.abc")
            }
        }

        Button {
            onCopyItem(item, false)
        } label: {
            Label("Copy Only", systemImage: "doc.on.doc")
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
        }

        Divider()

        Button(role: .destructive) {
            store.delete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }

    private var emptyListView: some View {
        VStack(spacing: 11) {
            Image(systemName: store.items.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 32, weight: .light))
                .foregroundColor(.secondary.opacity(0.75))
                .clipSymbolReplaceTransition()

            Text(store.items.isEmpty ? "No copied items yet" : "No matching clips")
                .font(.system(size: 13.5, weight: .semibold))

            Text(store.items.isEmpty
                 ? "Copy text, formatted text, or images with ⌘C and they will appear here automatically."
                 : "Try a different search term, filter tab, or category.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Preview Pane

    private var previewPane: some View {
        Group {
            if let item = selectedItem {
                VStack(alignment: .leading, spacing: 10) {
                    // Metadata header
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if item.isPinned {
                                    Label("Pinned", systemImage: "pin.fill")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.orange)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(Color.orange.opacity(0.15))
                                        .clipShape(Capsule())
                                }
                                if item.isRichText {
                                    Label("Styled", systemImage: "textformat")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(.purple)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(Color.purple.opacity(0.14))
                                        .clipShape(Capsule())
                                }
                                if let label = item.customLabel, !label.isEmpty {
                                    Text(label)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .lineLimit(1)
                                } else if item.isImage {
                                    Text("Copied Image")
                                        .font(.system(size: 13.5, weight: .semibold))
                                } else {
                                    Text(item.isLink ? "Link" : (item.isMultiLine ? "Multi-line Snippet" : "Copied Text"))
                                        .font(.system(size: 13.5, weight: .semibold))
                                }
                            }

                            HStack(spacing: 7) {
                                Text(Self.detailDateFormatter.string(from: item.copiedAt))
                                if store.settings.showSourceApp, let app = item.sourceAppName, !app.isEmpty {
                                    Text("•")
                                    Text(app)
                                }
                                if let fontSummary = item.fontSummary {
                                    Text("•")
                                    Text(fontSummary)
                                        .lineLimit(1)
                                }
                            }
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                        }

                        Spacer()

                        // Category dropdown picker right in preview header
                        categoryPickerMenu(for: item)
                    }

                    // Stats row
                    HStack(spacing: 5) {
                        if item.isImage {
                            if let dims = item.formattedImageDimensions {
                                statBadge(dims)
                            }
                            if let size = item.formattedByteSize {
                                statBadge(size)
                            }
                            statBadge("PNG")
                        } else {
                            statBadge("\(item.characterCount) chars")
                            statBadge("\(item.wordCount) words")
                            if item.lineCount > 1 {
                                statBadge("\(item.lineCount) lines")
                            }
                        }
                        Spacer()
                    }

                    // Content preview area
                    previewContentView(for: item)
                        .id(item.id)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.99)))

                    // Accessibility hint banner when auto-paste needs permission
                    if store.settings.autoPasteOnSelect && !viewModel.accessibilityGranted {
                        HStack(spacing: 7) {
                            Image(systemName: "info.circle.fill")
                                .foregroundColor(.orange)
                                .font(.system(size: 12))
                            Text("Enable Accessibility in Settings to auto-paste directly into apps.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("Enable") {
                                PasteHelper.isAccessibilityGranted(prompt: true)
                                PasteHelper.openAccessibilitySettings()
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .buttonStyle(.link)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }

                    // Action bar
                    ClipGlassContainer(spacing: 7) {
                        HStack(spacing: 7) {
                            Button {
                                triggerCopyCheck(for: item.id)
                                onPasteItem(item, false)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: viewModel.copiedFeedbackID == item.id
                                          ? "checkmark"
                                          : (canAutoPaste ? "doc.on.clipboard.fill" : "doc.on.doc.fill"))
                                        .clipSymbolReplaceTransition()
                                    Text(viewModel.copiedFeedbackID == item.id
                                         ? "Copied"
                                         : (canAutoPaste ? (item.isImage ? "Paste Image" : "Paste") : "Copy"))
                                }
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                            }
                            .clipGlassButton(prominent: true, tint: viewModel.copiedFeedbackID == item.id ? .green : .accentColor)

                            if item.isRichText && !item.isImage {
                                Button {
                                    triggerCopyCheck(for: item.id)
                                    onPasteItem(item, true)
                                } label: {
                                    Label("Plain Text", systemImage: "textformat.abc")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .clipGlassButton()
                                .help("Paste without font or color formatting (⌥↩)")
                            } else if canAutoPaste && !item.isImage {
                                Button {
                                    triggerCopyCheck(for: item.id)
                                    onCopyItem(item, false)
                                } label: {
                                    Label("Copy Only", systemImage: "doc.on.doc")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .clipGlassButton()
                            }

                            if item.isImage {
                                Button {
                                    store.openImageInPreview(item)
                                } label: {
                                    Label("Preview", systemImage: "eye")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .clipGlassButton()

                                Button {
                                    store.saveImageAs(item)
                                } label: {
                                    Image(systemName: "square.and.arrow.down")
                                        .font(.system(size: 12))
                                        .frame(width: 22, height: 18)
                                }
                                .clipGlassButton()
                                .help("Save Image As…")
                            } else if item.isLink, let url = URL(string: item.trimmedText) {
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    Label("Open", systemImage: "safari")
                                        .font(.system(size: 11.5, weight: .medium))
                                }
                                .clipGlassButton()
                            }

                            Spacer()

                            Button {
                                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                    viewModel.pinBounceTrigger += 1
                                    store.togglePin(item)
                                }
                            } label: {
                                Image(systemName: item.isPinned ? "pin.slash.fill" : "pin")
                                    .font(.system(size: 12))
                                    .foregroundColor(item.isPinned ? .orange : .primary)
                                    .clipSymbolReplaceTransition()
                                    .clipSymbolBounce(value: viewModel.pinBounceTrigger, enabled: !reduceMotion)
                                    .frame(width: 22, height: 18)
                            }
                            .clipGlassButton()
                            .help(item.isPinned ? "Unpin (⌘P)" : "Pin (⌘P)")

                            Button {
                                viewModel.editingDraft = ClipEditDraft(item: item)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 12))
                                    .frame(width: 22, height: 18)
                            }
                            .clipGlassButton()
                            .help("Edit label, category, or text (⌘E)")

                            Button(role: .destructive) {
                                withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
                                    store.delete(item)
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .frame(width: 22, height: 18)
                            }
                            .clipGlassButton()
                            .help("Delete (⌘⌫)")
                        }
                    }
                }
                .padding(14)
                .animation(DesignMetrics.gentleEase(reduceMotion: reduceMotion), value: selectedItem?.id)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "text.cursor")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("Select a clip to preview")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func previewContentView(for item: ClipItem) -> some View {
        let shape = RoundedRectangle(cornerRadius: DesignMetrics.cardCornerRadius, style: .continuous)

        if item.isImage {
            ZStack {
                shape.fill(Color(NSColor.textBackgroundColor).opacity(DesignMetrics.usesLiquidGlass ? 0.50 : 0.60))
                if let img = store.image(for: item) {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
                        .padding(12)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.exclamationmark")
                            .font(.system(size: 26))
                            .foregroundColor(.secondary)
                        Text("Image file missing")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(shape.stroke(Color.primary.opacity(0.09), lineWidth: 1))
        } else if item.isRichText, let attributed = store.attributedString(for: item, allowHTMLParsing: !item.isLink) {
            RichTextPreviewView(attributedString: attributed)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    shape.fill(Color(NSColor.textBackgroundColor).opacity(DesignMetrics.usesLiquidGlass ? 0.72 : 0.85))
                )
                .clipShape(shape)
                .overlay(shape.stroke(Color.primary.opacity(0.09), lineWidth: 1))
        } else {
            ScrollView {
                Text(item.text)
                    .font(item.isMultiLine
                          ? .system(size: 12.5 * fontScale, design: .monospaced)
                          : .system(size: 13.5 * fontScale))
                    .foregroundColor(item.isLink ? accentColor : .primary)
                    .lineSpacing(3.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(14)
            }
            .clipSoftScrollEdge()
            .background(
                shape.fill(Color(NSColor.textBackgroundColor).opacity(DesignMetrics.usesLiquidGlass ? 0.58 : 0.65))
            )
            .overlay(shape.stroke(Color.primary.opacity(0.09), lineWidth: 1))
        }
    }

    private func categoryPickerMenu(for item: ClipItem) -> some View {
        let activeCat = store.category(for: item.categoryID)
        return Menu {
            Button {
                store.setCategory(nil, for: item)
            } label: {
                Label("No Category", systemImage: item.categoryID == nil ? "checkmark.circle.fill" : "circle")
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
            HStack(spacing: 5) {
                Image(systemName: activeCat?.symbolName ?? "folder")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(activeCat?.color.swiftUIColor ?? .secondary)
                Text(activeCat?.name ?? "Categorize")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.primary.opacity(0.86))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill((activeCat?.color.swiftUIColor ?? Color.primary).opacity(activeCat != nil ? 0.14 : 0.06))
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Assign category")
    }

    private func triggerCopyCheck(for id: UUID) {
        withAnimation(DesignMetrics.snappySpring(reduceMotion: reduceMotion)) {
            viewModel.copiedFeedbackID = id
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            if viewModel.copiedFeedbackID == id {
                withAnimation(DesignMetrics.gentleEase(reduceMotion: reduceMotion)) {
                    viewModel.copiedFeedbackID = nil
                }
            }
        }
    }

    private func statBadge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundColor(.secondary)
            .clipNumericTransition()
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Color.primary.opacity(0.06))
            .clipShape(Capsule())
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 12) {
            hintItem("↑↓", "Select")
            hintItem("↩", canAutoPaste ? "Paste" : "Copy")
            hintItem("⌥↩", "Plain")
            hintItem("⇧↩", "Copy")
            hintItem("⌘1–9", "Quick")
            hintItem("⌘P", "Pin")
            hintItem("⌘E", "Edit")
            hintItem("⌘⌫", "Delete")
            Spacer()
            hintItem("Esc", "Close")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func hintItem(_ key: String, _ label: String) -> some View {
        HStack(spacing: 3.5) {
            Text(key)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundColor(.primary.opacity(0.78))
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
    }
}

private struct ClipRowView: View {
    let item: ClipItem
    let category: ClipCategory?
    let thumbnail: NSImage?
    let shortcutNumber: Int?
    let isSelected: Bool
    let isHovered: Bool
    let showSourceApp: Bool
    let relativeTime: String
    let fontScale: CGFloat
    let accentColor: Color
    let highlightNamespace: Namespace.ID
    let reduceMotion: Bool
    let onHoverChange: (Bool) -> Void
    let onSelect: () -> Void
    let onDoubleClick: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(Color.primary.opacity(isSelected ? 0.25 : 0.12), lineWidth: 1)
                    )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5 * fontScale))
                            .foregroundColor(isSelected ? .white : .orange)
                            .clipSymbolReplaceTransition()
                    } else if item.isImage && thumbnail == nil {
                        Image(systemName: "photo")
                            .font(.system(size: 9.5 * fontScale, weight: .semibold))
                            .foregroundColor(isSelected ? .white.opacity(0.92) : .pink)
                    } else if item.isRichText {
                        Image(systemName: "textformat")
                            .font(.system(size: 9.5 * fontScale, weight: .semibold))
                            .foregroundColor(isSelected ? .white.opacity(0.92) : accentColor)
                    } else if item.isLink {
                        Image(systemName: "link")
                            .font(.system(size: 9.5 * fontScale, weight: .semibold))
                            .foregroundColor(isSelected ? .white.opacity(0.92) : accentColor)
                    } else if item.isMultiLine {
                        Image(systemName: "text.alignleft")
                            .font(.system(size: 9.5 * fontScale))
                            .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    }

                    Text(item.previewTitle)
                        .font(.system(size: 12.5 * fontScale, weight: item.customLabel != nil ? .semibold : .medium))
                        .foregroundColor(isSelected ? .white : .primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                if let secondary = item.secondaryPreview, !secondary.isEmpty {
                    Text(secondary)
                        .font(.system(size: 10.5 * fontScale))
                        .foregroundColor(isSelected ? .white.opacity(0.84) : .secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    if let category {
                        HStack(spacing: 2.5) {
                            Circle()
                                .fill(isSelected ? Color.white.opacity(0.85) : category.color.swiftUIColor)
                                .frame(width: 5.5, height: 5.5)
                            Text(category.name)
                                .lineLimit(1)
                        }
                        .font(.system(size: 9.5 * fontScale, weight: .semibold))
                        .foregroundColor(isSelected ? .white.opacity(0.92) : category.color.swiftUIColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule()
                                .fill(isSelected ? Color.white.opacity(0.18) : category.color.swiftUIColor.opacity(0.12))
                        )
                    }

                    Text(relativeTime)
                    if showSourceApp, let app = item.sourceAppName, !app.isEmpty {
                        Text("•")
                        Text(app)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 10 * fontScale))
                .foregroundColor(isSelected ? .white.opacity(0.80) : .secondary)
            }

            Spacer(minLength: 4)

            if isHovered && !isSelected {
                HStack(spacing: 5) {
                    Button(action: onPin) {
                        Image(systemName: item.isPinned ? "pin.slash" : "pin")
                            .font(.system(size: 10.5 * fontScale))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5 * fontScale))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else if let shortcutNumber {
                Text("⌘\(shortcutNumber)")
                    .font(.system(size: 10 * fontScale, weight: .semibold, design: .rounded))
                    .foregroundColor(isSelected ? .white.opacity(0.95) : .secondary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.white.opacity(0.22) : Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background {
            ZStack {
                if isSelected {
                    RoundedRectangle(cornerRadius: DesignMetrics.rowCornerRadius, style: .continuous)
                        .fill(accentColor)
                        .shadow(color: accentColor.opacity(0.28), radius: 6, y: 2)
                        .matchedGeometryEffect(id: "panelRowHighlight", in: highlightNamespace)
                } else if isHovered {
                    RoundedRectangle(cornerRadius: DesignMetrics.rowCornerRadius, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                }
            }
        }
        .scaleEffect(isHovered && !isSelected && !reduceMotion ? 1.01 : 1.0)
        .offset(x: isHovered && !isSelected && !reduceMotion ? 2 : 0)
        .contentShape(Rectangle())
        .animation(DesignMetrics.gentleEase(reduceMotion: reduceMotion), value: isHovered)
        .onHover { hovering in
            onHoverChange(hovering)
        }
        .onTapGesture(count: 2) {
            onSelect()
            onDoubleClick()
        }
        .onTapGesture(count: 1) {
            onSelect()
        }
    }
}
