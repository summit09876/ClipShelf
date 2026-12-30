import SwiftUI

@MainActor
final class SettingsViewModel: ObservableObject {
    @Published var accessibilityGranted: Bool = PasteHelper.isAccessibilityGranted(prompt: false)
    @Published var launchAtLoginStatus: LaunchAtLoginStatus = LaunchAtLoginManager.status
    @Published var showClearAllAlert: Bool = false
    @Published var showClearUnpinnedAlert: Bool = false
    @Published var launchAtLoginError: String?
    @Published var categoryDraft: CategoryEditorDraft?

    func refreshAccessibility() {
        accessibilityGranted = PasteHelper.isAccessibilityGranted(prompt: false)
        launchAtLoginStatus = LaunchAtLoginManager.status
    }
}

struct SettingsView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var viewModel: SettingsViewModel
    var onTestGlow: (() -> Void)? = nil

    private var appVersionString: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.6.0"
        if let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String, !build.isEmpty {
            return "\(short) (\(build))"
        }
        return short
    }

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }

            appearanceTab
                .tabItem {
                    Label("Appearance", systemImage: "paintbrush")
                }

            categoriesTab
                .tabItem {
                    Label("Categories", systemImage: "folder")
                }

            shortcutTab
                .tabItem {
                    Label("Shortcuts", systemImage: "keyboard")
                }

            storageTab
                .tabItem {
                    Label("Privacy & Storage", systemImage: "internaldrive")
                }
        }
        .frame(width: 544, height: 472)
        .padding(.top, 6)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .preferredColorScheme(store.settings.theme.colorScheme)
        .tint(store.settings.accentTheme.swiftUIColor)
        .onAppear {
            viewModel.refreshAccessibility()
        }
        .sheet(item: $viewModel.categoryDraft) { draft in
            CategoryEditorSheet(
                draft: draft,
                onSave: { name, symbol, color in
                    if let existing = draft.existingCategory {
                        store.updateCategory(existing, name: name, symbolName: symbol, color: color)
                    } else {
                        store.addCategory(name: name, symbolName: symbol, color: color)
                    }
                    viewModel.categoryDraft = nil
                },
                onCancel: {
                    viewModel.categoryDraft = nil
                }
            )
        }
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Image(systemName: DesignMetrics.usesLiquidGlass ? "sparkles" : "macwindow")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.accentColor)
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ClipShelf v\(appVersionString)")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(DesignMetrics.activeDesignEngineName)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Text(DesignMetrics.usesLiquidGlass ? "Native" : "Fallback")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(DesignMetrics.usesLiquidGlass ? .green : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((DesignMetrics.usesLiquidGlass ? Color.green : Color.secondary).opacity(0.14))
                        .clipShape(Capsule())
                }
            }

            Section("Startup") {
                Toggle("Start ClipShelf automatically when macOS starts", isOn: Binding(
                    get: { viewModel.launchAtLoginStatus.isEnabled || viewModel.launchAtLoginStatus == .requiresApproval },
                    set: { newValue in
                        let result = LaunchAtLoginManager.setEnabled(newValue)
                        viewModel.launchAtLoginStatus = result.status
                        store.settings.launchAtLogin = result.status.isEnabled
                        viewModel.launchAtLoginError = result.errorMessage
                    }
                ))

                HStack(spacing: 8) {
                    Text(viewModel.launchAtLoginStatus.descriptionText)
                        .font(.caption)
                        .foregroundColor(viewModel.launchAtLoginStatus == .requiresApproval ? .orange : .secondary)
                    Spacer()
                    if viewModel.launchAtLoginStatus == .requiresApproval {
                        Button("Open Login Items") {
                            LaunchAtLoginManager.openLoginItemsSettings()
                        }
                        .clipGlassButton()
                        .controlSize(.small)
                    }
                }

                if let launchAtLoginError = viewModel.launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            Section("Menu Bar Icon") {
                Picker("Clicking menu bar icon opens", selection: $store.settings.menuBarClickBehavior) {
                    ForEach(MenuBarClickBehavior.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                Picker("Recent items shown in menu", selection: $store.settings.quickMenuItemLimit) {
                    ForEach(AppSettings.quickMenuLimitOptions, id: \.self) { count in
                        Text("\(count) clips").tag(count)
                    }
                }

                Text("Right-click the menu bar icon anytime for the Quick Copy Menu. Hold Option (⌥) while clicking a styled clip to copy plain text.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Dynamic Island Glow") {
                HStack {
                    Toggle("Glow around notch / top edge when copying", isOn: $store.settings.showNotchGlow)
                    Spacer()
                    if let onTestGlow {
                        Button {
                            onTestGlow()
                        } label: {
                            Label("Test Glow", systemImage: "sparkles")
                        }
                        .clipGlassButton()
                        .controlSize(.small)
                    }
                }
            }

            Section {
                Toggle("Preserve exact fonts, colors & formatting (RTF / HTML)", isOn: $store.settings.preserveRichFormatting)
                Toggle("Auto-categorize Images, Links, and Code", isOn: $store.settings.autoCategorize)
                Toggle("Show source app name", isOn: $store.settings.showSourceApp)
                Toggle("Play subtle sound when copying", isOn: $store.settings.soundFeedback)
            }

            Section {
                Toggle("Auto-paste into active app on Enter / Double-click", isOn: $store.settings.autoPasteOnSelect)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility Permission")
                            .font(.system(size: 12.5, weight: .medium))
                        Text(viewModel.accessibilityGranted
                             ? "Granted — direct pasting is ready."
                             : "Optional — needed only for automatic ⌘V pasting.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(viewModel.accessibilityGranted ? "Recheck" : "Grant Access") {
                        if !viewModel.accessibilityGranted {
                            PasteHelper.isAccessibilityGranted(prompt: true)
                            PasteHelper.openAccessibilitySettings()
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            viewModel.refreshAccessibility()
                        }
                    }
                    .clipGlassButton(prominent: !viewModel.accessibilityGranted, tint: .accentColor)
                }
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
    }

    // MARK: - Appearance

    private var appearanceTab: some View {
        Form {
            Section("Theme") {
                HStack(spacing: 8) {
                    ForEach(AppTheme.allCases) { theme in
                        let isSelected = store.settings.theme == theme
                        Button {
                            store.settings.theme = theme
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: theme.symbolName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(isSelected ? store.settings.accentTheme.swiftUIColor : .secondary)
                                Text(theme.displayName)
                                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                                    .foregroundColor(isSelected ? .primary : .secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isSelected
                                          ? store.settings.accentTheme.swiftUIColor.opacity(0.16)
                                          : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(isSelected
                                            ? store.settings.accentTheme.swiftUIColor
                                            : Color.primary.opacity(0.08),
                                            lineWidth: isSelected ? 1.5 : 0.8)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 10) {
                    Text("Accent Color")
                        .font(.system(size: 12.5))
                    Spacer()
                    ForEach(AppAccent.allCases) { accent in
                        let isSelected = store.settings.accentTheme == accent
                        Button {
                            store.settings.accentTheme = accent
                        } label: {
                            Circle()
                                .fill(accent.swiftUIColor)
                                .frame(width: 20, height: 20)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary.opacity(isSelected ? 0.85 : 0.12), lineWidth: isSelected ? 2.2 : 0.8)
                                        .frame(width: isSelected ? 25 : 20, height: isSelected ? 25 : 20)
                                )
                        }
                        .buttonStyle(.plain)
                        .help(accent.displayName)
                    }
                }
            }

            Section("Font Size") {
                HStack(spacing: 10) {
                    Text("A")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)
                    Slider(value: $store.settings.fontScale, in: 0.85...1.45, step: 0.05)
                    Text("A")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.secondary)
                    Text("\(Int(round(store.settings.fontScale * 100)))%")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                    Button("Reset") {
                        store.settings.fontScale = 1.0
                    }
                    .clipGlassButton()
                    .controlSize(.small)
                    .disabled(abs(store.settings.fontScale - 1.0) < 0.01)
                }

                Text("Sample clip preview — \"Copied text scales live across Quick Copy and ClipShelf.\"")
                    .font(.system(size: 13 * CGFloat(store.settings.fontScale)))
                    .foregroundColor(.primary.opacity(0.88))
                    .lineLimit(2)
                    .padding(.vertical, 2)
            }

            Section("Window Box Sizes") {
                HStack(spacing: 8) {
                    ForEach(WindowSizePreset.allCases) { preset in
                        Button(preset.displayName) {
                            store.settings.quickMenuWidth = preset.quickMenuSize.width
                            store.settings.quickMenuHeight = preset.quickMenuSize.height
                            store.settings.panelWidth = preset.panelSize.width
                            store.settings.panelHeight = preset.panelSize.height
                        }
                        .clipGlassButton(
                            prominent: Int(store.settings.quickMenuWidth) == Int(preset.quickMenuSize.width)
                                && Int(store.settings.quickMenuHeight) == Int(preset.quickMenuSize.height),
                            tint: store.settings.accentTheme.swiftUIColor
                        )
                        .controlSize(.small)
                    }
                    Spacer()
                    Button("Reset") {
                        let d = WindowSizePreset.standard
                        store.settings.quickMenuWidth = d.quickMenuSize.width
                        store.settings.quickMenuHeight = d.quickMenuSize.height
                        store.settings.panelWidth = d.panelSize.width
                        store.settings.panelHeight = d.panelSize.height
                    }
                    .clipGlassButton()
                    .controlSize(.small)
                }

                sizeSliderRow(title: "Quick Copy Width", value: $store.settings.quickMenuWidth, range: 360...640)
                sizeSliderRow(title: "Quick Copy Height", value: $store.settings.quickMenuHeight, range: 480...860)
                sizeSliderRow(title: "Full Panel Width", value: $store.settings.panelWidth, range: 720...1160)
                sizeSliderRow(title: "Full Panel Height", value: $store.settings.panelHeight, range: 440...780)
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
    }

    private func sizeSliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .frame(width: 126, alignment: .leading)
            Slider(value: value, in: range, step: 2)
            Text("\(Int(round(value.wrappedValue))) pt")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(.secondary)
                .frame(width: 54, alignment: .trailing)
        }
    }

    // MARK: - Categories

    private var categoriesTab: some View {
        Form {
            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(store.categories.count) Categories")
                            .font(.system(size: 12.5, weight: .medium))
                            .clipNumericTransition()
                        Text("Deleting a category keeps all of your saved clips safely.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Restore Defaults") {
                        store.resetDefaultCategories()
                    }
                    .clipGlassButton()
                    .controlSize(.small)

                    Button {
                        viewModel.categoryDraft = CategoryEditorDraft(existingCategory: nil)
                    } label: {
                        Label("New", systemImage: "plus")
                    }
                    .clipGlassButton(prominent: true, tint: .accentColor)
                    .controlSize(.small)
                }
            }

            Section("All Categories") {
                ForEach(store.categories) { category in
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(category.color.swiftUIColor.opacity(0.16))
                            Image(systemName: category.symbolName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(category.color.swiftUIColor)
                        }
                        .frame(width: 26, height: 26)

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(category.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                if category.isBuiltIn {
                                    Text("Default")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.primary.opacity(0.06))
                                        .clipShape(Capsule())
                                }
                            }
                            let count = store.itemCount(in: category.id)
                            Text("\(count) clip\(count == 1 ? "" : "s")")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .clipNumericTransition()
                        }

                        Spacer()

                        Button {
                            viewModel.categoryDraft = CategoryEditorDraft(existingCategory: category)
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 11.5))
                        }
                        .clipGlassButton()
                        .controlSize(.small)

                        Button(role: .destructive) {
                            store.deleteCategory(category)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                        }
                        .clipGlassButton()
                        .controlSize(.small)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
    }

    // MARK: - Shortcuts

    private var shortcutTab: some View {
        Form {
            Section {
                Picker("Global Shortcut", selection: $store.settings.hotkeyPreset) {
                    ForEach(HotkeyPreset.allCases) { preset in
                        Text("\(preset.displayLabel)  —  \(preset.descriptionText)")
                            .tag(preset)
                    }
                }

                Text("Press this shortcut anywhere on your Mac to open or hide ClipShelf.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Inside ClipShelf") {
                shortcutRow("↑ / ↓", "Move selection")
                shortcutRow("↩", "Paste with original font, color, or image")
                shortcutRow("⌥↩", "Paste as plain text (strip formatting)")
                shortcutRow("⇧↩", "Copy without pasting")
                shortcutRow("⌘1 – ⌘9", "Quick-grab one of the top 9 clips")
                shortcutRow("⌘P", "Pin or unpin selected clip")
                shortcutRow("⌘E", "Edit label, category, or text")
                shortcutRow("⌘F", "Focus search field")
                shortcutRow("⌘⌫", "Delete selected clip")
                shortcutRow("Esc", "Clear search or close panel")
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
    }

    private func shortcutRow(_ key: String, _ description: String) -> some View {
        HStack {
            Text(description)
                .font(.system(size: 12))
            Spacer()
            Text(key)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.secondary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(Color.primary.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }

    // MARK: - Storage

    private var storageTab: some View {
        Form {
            Section {
                Picker("History Limit (unpinned)", selection: $store.settings.maxHistoryCount) {
                    ForEach(AppSettings.historyLimitOptions, id: \.self) { count in
                        Text("\(count) items").tag(count)
                    }
                }

                Picker("Max Copied Image Size", selection: $store.settings.maxImageMegabytes) {
                    ForEach(AppSettings.imageLimitOptions, id: \.self) { mb in
                        Text("\(mb) MB").tag(mb)
                    }
                }

                Toggle("Ignore passwords & concealed clipboard items", isOn: $store.settings.ignoreConcealedContent)

                Text("Pinned clips are never removed when trimming history.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Backup & Data") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text("\(store.items.count) clips")
                                .clipNumericTransition()
                            Text("· \(store.imageCount) images · \(store.richTextCount) styled · \(store.pinnedCount) pinned")
                                .foregroundColor(.secondary)
                                .clipNumericTransition()
                        }
                        .font(.system(size: 12.5, weight: .medium))

                        Text("Stored locally at ~/Library/Application Support/ClipShelf/")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Show in Finder") {
                        store.revealStorageInFinder()
                    }
                    .clipGlassButton()
                }

                ClipGlassContainer(spacing: 8) {
                    HStack(spacing: 10) {
                        Button("Export JSON…") {
                            store.exportHistory(as: .json)
                        }
                        .clipGlassButton()
                        Button("Export Text…") {
                            store.exportHistory(as: .plainText)
                        }
                        .clipGlassButton()
                        Spacer()
                    }
                }
            }

            Section("Danger Zone") {
                HStack {
                    Button("Clear Unpinned (\(store.unpinnedCount))") {
                        viewModel.showClearUnpinnedAlert = true
                    }
                    .clipGlassButton()
                    .disabled(store.unpinnedCount == 0)

                    Spacer()

                    Button("Clear All History…", role: .destructive) {
                        viewModel.showClearAllAlert = true
                    }
                    .clipGlassButton()
                    .disabled(store.items.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
        .alert("Clear unpinned clips?", isPresented: $viewModel.showClearUnpinnedAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Unpinned", role: .destructive) {
                store.clearUnpinned()
            }
        } message: {
            Text("All unpinned history will be deleted. Your pinned clips will stay safe.")
        }
        .alert("Clear all clipboard history?", isPresented: $viewModel.showClearAllAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Clear All", role: .destructive) {
                store.clearAll()
            }
        } message: {
            Text("This permanently deletes all saved clips, images, and styled formatting, including pinned items.")
        }
    }
}
