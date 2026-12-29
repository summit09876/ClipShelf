import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: ClipboardStore

    @State private var accessibilityGranted: Bool = PasteHelper.isAccessibilityGranted(prompt: false)
    @State private var showClearAllAlert: Bool = false
    @State private var showClearUnpinnedAlert: Bool = false
    @State private var launchAtLoginError: String?

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("General", systemImage: "gearshape")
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
        .frame(width: 486, height: 376)
        .padding(.top, 6)
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .onAppear {
            accessibilityGranted = PasteHelper.isAccessibilityGranted(prompt: false)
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
                        Text("Design Engine")
                            .font(.system(size: 12.5, weight: .medium))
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

            Section {
                Toggle("Launch ClipShelf at login", isOn: Binding(
                    get: { store.settings.launchAtLogin },
                    set: { newValue in
                        let ok = LaunchAtLoginManager.setEnabled(newValue)
                        if ok {
                            store.settings.launchAtLogin = newValue
                            launchAtLoginError = nil
                        } else {
                            launchAtLoginError = "Move ClipShelf.app into /Applications to enable Launch at Login."
                        }
                    }
                ))

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundColor(.orange)
                }

                Toggle("Show source app name", isOn: $store.settings.showSourceApp)
                Toggle("Play subtle sound when copying", isOn: $store.settings.soundFeedback)
            }

            Section {
                Toggle("Auto-paste into active app on Enter / Double-click", isOn: $store.settings.autoPasteOnSelect)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Accessibility Permission")
                            .font(.system(size: 12.5, weight: .medium))
                        Text(accessibilityGranted
                             ? "Granted — direct pasting is ready."
                             : "Optional — needed only for automatic ⌘V pasting.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(accessibilityGranted ? "Recheck" : "Grant Access") {
                        if !accessibilityGranted {
                            PasteHelper.isAccessibilityGranted(prompt: true)
                            PasteHelper.openAccessibilitySettings()
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            accessibilityGranted = PasteHelper.isAccessibilityGranted(prompt: false)
                        }
                    }
                    .clipGlassButton(prominent: !accessibilityGranted, tint: .accentColor)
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
                shortcutRow("↩", "Paste selected clip (or copy if no permission)")
                shortcutRow("⇧↩", "Copy selected clip without pasting")
                shortcutRow("⌘1 – ⌘9", "Quick-grab one of the top 9 clips")
                shortcutRow("⌘P", "Pin or unpin selected clip")
                shortcutRow("⌘E", "Edit clip text or add a custom label")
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

                Toggle("Ignore passwords & concealed clipboard items", isOn: $store.settings.ignoreConcealedContent)

                Text("Pinned clips are never removed when trimming history.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Backup & Data") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text("\(store.items.count) total clips")
                                .clipNumericTransition()
                            Text("(\(store.pinnedCount) pinned)")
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
                        showClearUnpinnedAlert = true
                    }
                    .clipGlassButton()
                    .disabled(store.unpinnedCount == 0)

                    Spacer()

                    Button("Clear All History…", role: .destructive) {
                        showClearAllAlert = true
                    }
                    .clipGlassButton()
                    .disabled(store.items.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .clipSoftScrollEdge()
        .alert("Clear unpinned clips?", isPresented: $showClearUnpinnedAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Unpinned", role: .destructive) {
                store.clearUnpinned()
            }
        } message: {
            Text("All unpinned history will be deleted. Your pinned clips will stay safe.")
        }
        .alert("Clear all clipboard history?", isPresented: $showClearAllAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Clear All", role: .destructive) {
                store.clearAll()
            }
        } message: {
            Text("This permanently deletes all saved clips, including pinned ones.")
        }
    }
}
