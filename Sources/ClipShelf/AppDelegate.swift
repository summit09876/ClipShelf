import AppKit
import Combine
import QuartzCore
import SwiftUI

private final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ClipboardStore()
    private let viewModel = PanelViewModel()
    private let settingsViewModel = SettingsViewModel()
    private let hotKeyManager = HotKeyManager()

    private var statusItem: NSStatusItem?
    private var panel: FloatingPanel?
    private var settingsWindow: NSWindow?
    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var isAnimatingClose: Bool = false
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPanel()
        setupHotKey()
        setupObservers()
        setupKeyMonitor()

        updateStatusIcon(isPaused: store.isPaused)
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stopMonitoring()
        store.flushSaveSynchronously()
        hotKeyManager.unregister()
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    // MARK: - Setup

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ClipShelf")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "ClipShelf — Click to view clipboard history"
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    private func setupPanel() {
        let contentView = ClipboardPanelView(
            store: store,
            viewModel: viewModel,
            onPasteItem: { [weak self] item, asPlainText in
                self?.selectAndPaste(item, asPlainText: asPlainText)
            },
            onCopyItem: { [weak self] item, asPlainText in
                self?.selectAndCopyOnly(item, asPlainText: asPlainText)
            },
            onOpenSettings: { [weak self] in
                self?.hidePanel(animated: false)
                self?.openSettingsWindow()
            },
            onClose: { [weak self] in
                self?.hidePanel()
            }
        )

        let panelRect = NSRect(x: 0, y: 0, width: DesignMetrics.panelWidth, height: DesignMetrics.panelHeight)
        let hostingView = NSHostingView(rootView: contentView)
        hostingView.sizingOptions = []
        hostingView.frame = panelRect
        hostingView.autoresizingMask = [.width, .height]

        let panel = FloatingPanel(
            contentRect: panelRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        // Native Liquid Glass panel backing on macOS 26 Tahoe & macOS 27 Golden Gate
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView(frame: panelRect)
            glassView.style = .regular
            glassView.cornerRadius = DesignMetrics.panelCornerRadius
            glassView.contentView = hostingView
            panel.contentView = glassView
        } else {
            panel.contentView = hostingView
        }
        #else
        panel.contentView = hostingView
        #endif

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.delegate = self

        self.panel = panel
    }

    private func setupHotKey() {
        hotKeyManager.onHotKeyPressed = { [weak self] in
            Task { @MainActor [weak self] in
                self?.togglePanel()
            }
        }
        hotKeyManager.register(preset: store.settings.hotkeyPreset)

        store.onHotkeyPresetChanged = { [weak self] preset in
            self?.hotKeyManager.register(preset: preset)
        }
    }

    private func setupObservers() {
        store.$isPaused
            .receive(on: DispatchQueue.main)
            .sink { [weak self] paused in
                self?.updateStatusIcon(isPaused: paused)
            }
            .store(in: &cancellables)

        store.$settings
            .map(\.menuBarClickBehavior)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusIcon(isPaused: self.store.isPaused)
            }
            .store(in: &cancellables)
    }

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleLocalKeyDown(event)
        }
    }

    // MARK: - Status Item Quick Copy Menu

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            showQuickMenuOrPanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showContextMenu()
        } else {
            showQuickMenuOrPanel()
        }
    }

    private func showQuickMenuOrPanel() {
        switch store.settings.menuBarClickBehavior {
        case .quickMenu:
            showContextMenu()
        case .fullPanel:
            togglePanel()
        }
    }

    private func showContextMenu() {
        guard let statusItem else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false

        let pinnedItems = store.items.filter { $0.isPinned }
        let recentLimit = max(1, store.settings.quickMenuItemLimit)
        let recentItems = Array(store.items.filter { !$0.isPinned }.prefix(recentLimit))

        let willAutoPaste = store.settings.autoPasteOnSelect && PasteHelper.isAccessibilityGranted(prompt: false)
        let headerTitle = willAutoPaste ? "Recent Copies — Click to Paste" : "Recent Copies — Click to Copy"

        if store.items.isEmpty {
            let emptyItem = NSMenuItem(title: "No copied items yet (press ⌘C)", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        } else {
            if !pinnedItems.isEmpty {
                menu.addItem(makeSectionHeader("Pinned"))
                for item in pinnedItems.prefix(8) {
                    menu.addItem(makeClipMenuItem(item, keyEquivalent: ""))
                }
                if !recentItems.isEmpty {
                    menu.addItem(.separator())
                }
            }

            if !recentItems.isEmpty {
                menu.addItem(makeSectionHeader(headerTitle))
                for (index, item) in recentItems.enumerated() {
                    let shortcut = index < 9 ? "\(index + 1)" : ""
                    menu.addItem(makeClipMenuItem(item, keyEquivalent: shortcut))
                }
            }
        }

        menu.addItem(.separator())

        let openItem = NSMenuItem(
            title: "Open Full ClipShelf… (\(store.settings.hotkeyPreset.displayLabel))",
            action: #selector(menuOpenPanel),
            keyEquivalent: ""
        )
        openItem.target = self
        openItem.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        menu.addItem(openItem)

        let pauseItem = NSMenuItem(
            title: store.isPaused ? "Resume Capture" : "Pause Capture",
            action: #selector(menuTogglePause),
            keyEquivalent: ""
        )
        pauseItem.target = self
        pauseItem.image = NSImage(systemSymbolName: store.isPaused ? "play.circle" : "pause.circle", accessibilityDescription: nil)
        menu.addItem(pauseItem)

        let clearItem = NSMenuItem(
            title: "Clear Unpinned History (\(store.unpinnedCount))",
            action: #selector(menuClearUnpinned),
            keyEquivalent: ""
        )
        clearItem.target = self
        clearItem.isEnabled = store.unpinnedCount > 0
        clearItem.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        menu.addItem(clearItem)

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(menuOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit ClipShelf",
            action: #selector(menuQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func makeSectionHeader(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return .sectionHeader(title: title)
        } else {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            return item
        }
    }

    private func makeClipMenuItem(_ item: ClipItem, keyEquivalent: String) -> NSMenuItem {
        let rawTitle = item.previewTitle
        let maxLen = 50
        let displayTitle: String
        if rawTitle.count > maxLen {
            displayTitle = String(rawTitle.prefix(maxLen - 1)) + "…"
        } else {
            displayTitle = rawTitle
        }

        let menuItem = NSMenuItem(
            title: displayTitle,
            action: #selector(menuCopyClip(_:)),
            keyEquivalent: keyEquivalent
        )
        menuItem.target = self
        menuItem.representedObject = item.id
        if !keyEquivalent.isEmpty {
            menuItem.keyEquivalentModifierMask = []
        }

        // Attach thumbnail for images, or clean semantic SF Symbol for text/links/categories
        if item.isImage, let img = store.image(for: item) {
            menuItem.image = makeMenuThumbnail(for: img)
        } else if item.isPinned {
            menuItem.image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: "Pinned")
        } else if let cat = store.category(for: item.categoryID) {
            menuItem.image = NSImage(systemSymbolName: cat.symbolName, accessibilityDescription: cat.name)
        } else if item.isRichText {
            menuItem.image = NSImage(systemSymbolName: "textformat", accessibilityDescription: "Formatted text")
        } else if item.isLink {
            menuItem.image = NSImage(systemSymbolName: "link", accessibilityDescription: "Link")
        } else {
            menuItem.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: "Text")
        }

        // Build subtle subtitle (macOS 14.4+)
        var metaParts: [String] = []
        if let cat = store.category(for: item.categoryID) {
            metaParts.append(cat.name)
        }
        if item.isRichText && !item.isImage {
            metaParts.append("Formatted")
        }
        if let dims = item.formattedImageDimensions, item.isImage {
            metaParts.append(dims)
        }
        if store.settings.showSourceApp, let app = item.sourceAppName, !app.isEmpty {
            metaParts.append(app)
        }
        if #available(macOS 14.4, *), !metaParts.isEmpty {
            menuItem.subtitle = metaParts.joined(separator: " · ")
        }

        // Tooltip shows fuller text preview on hover
        if !item.isImage {
            let fullPreview = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let clipped = fullPreview.count > 300 ? String(fullPreview.prefix(299)) + "…" : fullPreview
            menuItem.toolTip = clipped
        }

        return menuItem
    }

    private func makeMenuThumbnail(for image: NSImage) -> NSImage {
        let targetSize = NSSize(width: 28, height: 20)
        let thumb = NSImage(size: targetSize)
        thumb.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        let rect = NSRect(origin: .zero, size: targetSize)
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.addClip()

        let srcSize = image.size
        if srcSize.width > 0 && srcSize.height > 0 {
            let scale = max(targetSize.width / srcSize.width, targetSize.height / srcSize.height)
            let drawW = srcSize.width * scale
            let drawH = srcSize.height * scale
            let drawRect = NSRect(
                x: (targetSize.width - drawW) / 2,
                y: (targetSize.height - drawH) / 2,
                width: drawW,
                height: drawH
            )
            image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        thumb.unlockFocus()
        thumb.isTemplate = false
        return thumb
    }

    @objc private func menuCopyClip(_ sender: NSMenuItem) {
        guard let itemID = sender.representedObject as? UUID,
              let item = store.items.first(where: { $0.id == itemID }) else {
            return
        }

        let optionHeld = NSApp.currentEvent?.modifierFlags.contains(.option) == true
        let shouldAutoPaste = store.settings.autoPasteOnSelect && PasteHelper.isAccessibilityGranted(prompt: false)

        store.copyToPasteboard(item, asPlainText: optionHeld, playFeedback: true)

        if shouldAutoPaste {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                PasteHelper.simulatePaste()
            }
        }
    }

    @objc private func menuOpenPanel() { showPanel() }
    @objc private func menuTogglePause() { store.isPaused.toggle() }
    @objc private func menuClearUnpinned() { store.clearUnpinned() }
    @objc private func menuOpenSettings() { openSettingsWindow() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func updateStatusIcon(isPaused: Bool) {
        guard let button = statusItem?.button else { return }
        button.alphaValue = isPaused ? 0.45 : 1.0
        if isPaused {
            button.toolTip = "ClipShelf (Paused) — Click for quick copy menu"
        } else if store.settings.menuBarClickBehavior == .quickMenu {
            button.toolTip = "ClipShelf — Click for quick copy · \(store.settings.hotkeyPreset.displayLabel) for full panel"
        } else {
            button.toolTip = "ClipShelf — Click or press \(store.settings.hotkeyPreset.displayLabel)"
        }
    }

    // MARK: - Panel Lifecycle & Animations

    private func togglePanel() {
        if panel?.isVisible == true && !isAnimatingClose {
            hidePanel()
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let panel else { return }
        isAnimatingClose = false

        if let frontApp = NSWorkspace.shared.frontmostApplication,
           frontApp.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = frontApp
        }

        let visibleItems = store.filteredItems(
            search: viewModel.searchText,
            filter: viewModel.selectedFilter,
            categoryID: viewModel.selectedCategoryID
        )
        viewModel.resetForOpen(items: visibleItems)

        let targetOrigin = preferredPanelOrigin(for: panel)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if reduceMotion {
            panel.setFrameOrigin(targetOrigin)
            panel.alphaValue = 1.0
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            return
        }

        let startOrigin = NSPoint(x: targetOrigin.x, y: targetOrigin.y + 10)
        panel.setFrameOrigin(startOrigin)
        panel.alphaValue = 0.0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
            panel.animator().alphaValue = 1.0
            panel.animator().setFrameOrigin(targetOrigin)
        }
    }

    private func hidePanel(animated: Bool = true) {
        guard let panel, panel.isVisible, !isAnimatingClose else { return }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        guard animated && !reduceMotion else {
            panel.orderOut(nil)
            panel.alphaValue = 1.0
            return
        }

        isAnimatingClose = true
        let startOrigin = panel.frame.origin
        let endOrigin = NSPoint(x: startOrigin.x, y: startOrigin.y + 8)

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
            panel.animator().setFrameOrigin(endOrigin)
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isAnimatingClose else { return }
                panel.orderOut(nil)
                panel.setFrameOrigin(startOrigin)
                panel.alphaValue = 1.0
                self.isAnimatingClose = false
            }
        })
    }

    private func preferredPanelOrigin(for panel: NSPanel) -> NSPoint {
        let mouseLocation = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main

        guard let visibleFrame = screen?.visibleFrame else {
            panel.center()
            return panel.frame.origin
        }

        let panelSize = panel.frame.size
        let x = visibleFrame.midX - (panelSize.width / 2)
        let y = visibleFrame.maxY - panelSize.height - (visibleFrame.height * 0.13)
        let clampedY = max(visibleFrame.minY + 24, y)
        return NSPoint(x: round(x), y: round(clampedY))
    }

    // MARK: - Selection Actions

    private func selectAndPaste(_ item: ClipItem, asPlainText: Bool) {
        let shouldAutoPaste = store.settings.autoPasteOnSelect && PasteHelper.isAccessibilityGranted(prompt: false)
        store.copyToPasteboard(item, asPlainText: asPlainText, playFeedback: !shouldAutoPaste)
        let targetApp = previousApp

        hidePanel(animated: false)

        guard shouldAutoPaste else {
            return
        }

        if let targetApp {
            if #available(macOS 14.0, *) {
                targetApp.activate()
            } else {
                targetApp.activate(options: [.activateIgnoringOtherApps])
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            PasteHelper.simulatePaste()
        }
    }

    private func selectAndCopyOnly(_ item: ClipItem, asPlainText: Bool) {
        store.copyToPasteboard(item, asPlainText: asPlainText, playFeedback: true)
        hidePanel(animated: false)
    }

    // MARK: - Settings Window

    private func openSettingsWindow() {
        settingsViewModel.refreshAccessibility()
        if let existing = settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hostingController = NSHostingController(rootView: SettingsView(store: store, viewModel: settingsViewModel))
        let window = NSWindow(contentViewController: hostingController)
        window.title = "ClipShelf Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.setContentSize(NSSize(width: 528, height: 476))
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self

        self.settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Keyboard Navigation

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        guard let panel, panel.isVisible, !isAnimatingClose, event.window == panel else {
            return event
        }

        if viewModel.isPresentingModalSheet {
            return event
        }

        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let visibleItems = store.filteredItems(
            search: viewModel.searchText,
            filter: viewModel.selectedFilter,
            categoryID: viewModel.selectedCategoryID
        )
        let currentItem: ClipItem? = {
            if let id = viewModel.selectedItemID, let found = visibleItems.first(where: { $0.id == id }) {
                return found
            }
            return visibleItems.first
        }()

        // Escape
        if event.keyCode == 53 {
            if !viewModel.searchText.isEmpty {
                viewModel.searchText = ""
            } else {
                hidePanel()
            }
            return nil
        }

        // Down arrow
        if event.keyCode == 125 && flags.isEmpty {
            viewModel.moveSelection(delta: 1, in: visibleItems)
            return nil
        }

        // Up arrow
        if event.keyCode == 126 && flags.isEmpty {
            viewModel.moveSelection(delta: -1, in: visibleItems)
            return nil
        }

        // Return / Keypad Enter
        if event.keyCode == 36 || event.keyCode == 76 {
            if let item = currentItem {
                if flags == .shift {
                    selectAndCopyOnly(item, asPlainText: false)
                } else if flags == .option {
                    selectAndPaste(item, asPlainText: true)
                } else if flags.isEmpty {
                    selectAndPaste(item, asPlainText: false)
                } else {
                    return event
                }
            }
            return nil
        }

        // Command shortcuts
        if flags == .command {
            let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

            if let digit = Int(key), (1...9).contains(digit) {
                let idx = digit - 1
                if idx < visibleItems.count {
                    selectAndPaste(visibleItems[idx], asPlainText: false)
                }
                return nil
            }

            switch key {
            case "p":
                if let item = currentItem {
                    store.togglePin(item)
                }
                return nil
            case "e":
                if let item = currentItem {
                    viewModel.editingDraft = ClipEditDraft(item: item)
                }
                return nil
            case "f":
                viewModel.focusSearchTrigger += 1
                return nil
            case ",":
                hidePanel(animated: false)
                openSettingsWindow()
                return nil
            default:
                break
            }

            if event.keyCode == 51 {
                if let item = currentItem {
                    store.delete(item)
                }
                return nil
            }
        }

        return event
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        guard let resigningWindow = notification.object as? NSWindow else { return }
        if resigningWindow === panel, !viewModel.isPresentingModalSheet {
            hidePanel()
        }
    }
}
