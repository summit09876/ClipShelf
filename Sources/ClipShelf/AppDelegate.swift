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
    private let quickMenuViewModel = QuickMenuViewModel()
    private let settingsViewModel = SettingsViewModel()
    private let hotKeyManager = HotKeyManager()
    private let notchGlow = NotchGlowController()

    private var statusItem: NSStatusItem?
    private var panel: FloatingPanel?
    private var quickMenuPanel: FloatingPanel?
    private var settingsWindow: NSWindow?
    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var isAnimatingClose: Bool = false
    private var isAnimatingQuickMenuClose: Bool = false
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPanel()
        setupQuickMenuPanel()
        setupHotKey()
        setupObservers()
        setupKeyMonitor()

        store.settings.launchAtLogin = LaunchAtLoginManager.isEnabled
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
            button.toolTip = "ClipShelf — Click for quick copy"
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

        let panelRect = NSRect(x: 0, y: 0, width: CGFloat(store.settings.panelWidth), height: CGFloat(store.settings.panelHeight))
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
        applyGlassContainer(hostingView: hostingView, to: panel, rect: panelRect, cornerRadius: DesignMetrics.panelCornerRadius)

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.appearance = store.settings.theme.nsAppearance
        panel.delegate = self

        self.panel = panel
    }

    private func setupQuickMenuPanel() {
        let contentView = QuickMenuPanelView(
            store: store,
            viewModel: quickMenuViewModel,
            onSelectItem: { [weak self] item, asPlainText in
                self?.handleQuickMenuSelection(item, asPlainText: asPlainText)
            },
            onOpenFullPanel: { [weak self] in
                self?.hideQuickMenu(animated: false)
                self?.showPanel()
            },
            onOpenSettings: { [weak self] in
                self?.hideQuickMenu(animated: false)
                self?.openSettingsWindow()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        let initialRect = NSRect(x: 0, y: 0, width: CGFloat(store.settings.quickMenuWidth), height: CGFloat(store.settings.quickMenuHeight))
        let hostingView = NSHostingView(rootView: contentView)
        hostingView.sizingOptions = []
        hostingView.frame = initialRect
        hostingView.autoresizingMask = [.width, .height]

        let menuPanel = FloatingPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        applyGlassContainer(hostingView: hostingView, to: menuPanel, rect: initialRect, cornerRadius: DesignMetrics.quickMenuCornerRadius)

        menuPanel.isOpaque = false
        menuPanel.backgroundColor = .clear
        menuPanel.hasShadow = true
        menuPanel.level = .popUpMenu
        menuPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        menuPanel.hidesOnDeactivate = false
        menuPanel.isMovableByWindowBackground = false
        menuPanel.appearance = store.settings.theme.nsAppearance
        menuPanel.delegate = self

        self.quickMenuPanel = menuPanel
    }

    private func applyGlassContainer(hostingView: NSView, to panel: NSPanel, rect: NSRect, cornerRadius: CGFloat) {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glassView = NSGlassEffectView(frame: rect)
            glassView.style = .regular
            glassView.cornerRadius = cornerRadius
            glassView.contentView = hostingView
            panel.contentView = glassView
        } else {
            panel.contentView = hostingView
        }
        #else
        panel.contentView = hostingView
        #endif
    }

    private func setupHotKey() {
        hotKeyManager.onHotKeyPressed = { [weak self] in
            Task { @MainActor [weak self] in
                self?.hideQuickMenu(animated: false)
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

        store.$settings
            .map(\.theme)
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] theme in
                self?.applyTheme(theme)
            }
            .store(in: &cancellables)

        store.$settings
            .map { [$0.quickMenuWidth, $0.quickMenuHeight, $0.panelWidth, $0.panelHeight] }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyWindowSizes()
            }
            .store(in: &cancellables)

        store.onClipCaptured = { [weak self] item in
            guard let self, self.store.settings.showNotchGlow else { return }
            let thumb = item.isImage ? self.store.image(for: item) : nil
            self.notchGlow.show(item: item, thumbnail: thumb)
        }
    }

    private func applyTheme(_ theme: AppTheme) {
        let appearance = theme.nsAppearance
        panel?.appearance = appearance
        quickMenuPanel?.appearance = appearance
        settingsWindow?.appearance = appearance
    }

    private func applyWindowSizes() {
        if let menuPanel = quickMenuPanel {
            let size = clampedQuickMenuSize()
            let origin = preferredQuickMenuOrigin(width: size.width, height: size.height)
            menuPanel.setFrame(NSRect(origin: origin, size: size), display: menuPanel.isVisible)
        }
        if let panel = panel {
            let size = clampedPanelSize()
            panel.setContentSize(size)
            if panel.isVisible {
                panel.setFrameOrigin(preferredPanelOrigin(for: panel))
            }
        }
    }

    private func clampedQuickMenuSize() -> NSSize {
        let screen = NSScreen.main?.visibleFrame
        let maxW = screen.map { max(360, $0.width - 24) } ?? 640
        let maxH = screen.map { max(480, $0.height - 24) } ?? 860
        let w = min(maxW, CGFloat(store.settings.quickMenuWidth))
        let h = min(maxH, CGFloat(store.settings.quickMenuHeight))
        return NSSize(width: round(w), height: round(h))
    }

    private func clampedPanelSize() -> NSSize {
        let screen = NSScreen.main?.visibleFrame
        let maxW = screen.map { max(720, $0.width - 32) } ?? 1160
        let maxH = screen.map { max(440, $0.height - 40) } ?? 780
        let w = min(maxW, CGFloat(store.settings.panelWidth))
        let h = min(maxH, CGFloat(store.settings.panelHeight))
        return NSSize(width: round(w), height: round(h))
    }

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleLocalKeyDown(event)
        }
    }

    // MARK: - Status Item Trigger

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            showQuickMenuOrPanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            toggleQuickMenu()
        } else {
            showQuickMenuOrPanel()
        }
    }

    private func showQuickMenuOrPanel() {
        switch store.settings.menuBarClickBehavior {
        case .quickMenu:
            toggleQuickMenu()
        case .fullPanel:
            togglePanel()
        }
    }

    private func updateStatusIcon(isPaused: Bool) {
        guard let button = statusItem?.button else { return }
        button.alphaValue = isPaused ? 0.45 : 1.0
        if isPaused {
            button.toolTip = "ClipShelf (Paused) — Click for quick copy"
        } else if store.settings.menuBarClickBehavior == .quickMenu {
            button.toolTip = "ClipShelf — Click for quick copy · \(store.settings.hotkeyPreset.displayLabel) for full panel"
        } else {
            button.toolTip = "ClipShelf — Click or press \(store.settings.hotkeyPreset.displayLabel)"
        }
    }

    // MARK: - Animated Quick Copy Dropdown

    private func toggleQuickMenu() {
        if quickMenuPanel?.isVisible == true && !isAnimatingQuickMenuClose {
            hideQuickMenu()
        } else {
            hidePanel(animated: false)
            showQuickMenu()
        }
    }

    private func currentQuickMenuItems() -> [ClipItem] {
        quickMenuViewModel.filteredItems(from: store)
    }

    private func computeQuickMenuHeight() -> CGFloat {
        return clampedQuickMenuSize().height
    }

    private func showQuickMenu() {
        guard let menuPanel = quickMenuPanel else { return }
        isAnimatingQuickMenuClose = false

        if let frontApp = NSWorkspace.shared.frontmostApplication,
           frontApp.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = frontApp
        }

        let items = currentQuickMenuItems()
        quickMenuViewModel.prepareForOpen(firstItemID: items.first?.id)

        let targetSize = clampedQuickMenuSize()
        let targetOrigin = preferredQuickMenuOrigin(width: targetSize.width, height: targetSize.height)
        let targetFrame = NSRect(origin: targetOrigin, size: targetSize)

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            menuPanel.setFrame(targetFrame, display: true)
            menuPanel.alphaValue = 1.0
            NSApp.activate(ignoringOtherApps: true)
            menuPanel.makeKeyAndOrderFront(nil)
            return
        }

        // Crisp GPU-smooth origin slide from beneath the menu bar icon (no per-frame resize relayout)
        let startOrigin = NSPoint(x: targetOrigin.x, y: targetOrigin.y + 10)
        menuPanel.setFrame(targetFrame, display: false)
        menuPanel.setFrameOrigin(startOrigin)
        menuPanel.alphaValue = 0.0
        NSApp.activate(ignoringOtherApps: true)
        menuPanel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            menuPanel.animator().alphaValue = 1.0
            menuPanel.animator().setFrameOrigin(targetOrigin)
        }
    }

    private func hideQuickMenu(animated: Bool = true) {
        guard let menuPanel = quickMenuPanel, menuPanel.isVisible, !isAnimatingQuickMenuClose else { return }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        guard animated && !reduceMotion else {
            menuPanel.orderOut(nil)
            menuPanel.alphaValue = 1.0
            return
        }

        isAnimatingQuickMenuClose = true
        let startOrigin = menuPanel.frame.origin
        let endOrigin = NSPoint(x: startOrigin.x, y: startOrigin.y + 8)

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            menuPanel.animator().alphaValue = 0.0
            menuPanel.animator().setFrameOrigin(endOrigin)
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isAnimatingQuickMenuClose else { return }
                menuPanel.orderOut(nil)
                menuPanel.setFrameOrigin(startOrigin)
                menuPanel.alphaValue = 1.0
                self.isAnimatingQuickMenuClose = false
            }
        })
    }

    private func preferredQuickMenuOrigin(width: CGFloat, height: CGFloat) -> NSPoint {
        if let button = statusItem?.button, let buttonWindow = button.window {
            let screenRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
            let screen = NSScreen.screens.first(where: { $0.frame.intersects(screenRect) }) ?? NSScreen.main
            var x = round(screenRect.midX - (width / 2))
            let y = round(screenRect.minY - height - 6)
            if let visible = screen?.visibleFrame {
                x = max(visible.minX + 8, min(visible.maxX - width - 8, x))
                return NSPoint(x: x, y: max(visible.minY + 8, y))
            }
            return NSPoint(x: x, y: y)
        }

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            return NSPoint(x: round(visible.maxX - width - 16), y: round(visible.maxY - height - 8))
        }
        return NSPoint(x: 400, y: 400)
    }

    private func handleQuickMenuSelection(_ item: ClipItem, asPlainText: Bool) {
        let shouldAutoPaste = store.settings.autoPasteOnSelect && PasteHelper.isAccessibilityGranted(prompt: false)
        let targetApp = previousApp
        let stayOpen = quickMenuViewModel.isPinnedOpen

        withAnimation(.easeOut(duration: 0.14)) {
            quickMenuViewModel.copiedItemID = item.id
        }

        store.copyToPasteboard(item, asPlainText: asPlainText, playFeedback: true)

        if store.settings.showNotchGlow {
            let thumb = item.isImage ? store.image(for: item) : nil
            notchGlow.show(
                item: item,
                thumbnail: thumb,
                overrideStyle: .copiedFromMenu,
                titleOverride: shouldAutoPaste && !stayOpen ? "Pasted" : (asPlainText ? "Copied Plain" : "Copied")
            )
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self else { return }

            if stayOpen {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    if self?.quickMenuViewModel.copiedItemID == item.id {
                        self?.quickMenuViewModel.copiedItemID = nil
                    }
                }
                return
            }

            self.hideQuickMenu(animated: true)

            if shouldAutoPaste {
                if let targetApp {
                    if #available(macOS 14.0, *) {
                        targetApp.activate()
                    } else {
                        targetApp.activate(options: [.activateIgnoringOtherApps])
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
                    PasteHelper.simulatePaste()
                }
            }
        }
    }

    // MARK: - Full Floating Panel Lifecycle & Animations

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

        let startOrigin = NSPoint(x: targetOrigin.x, y: targetOrigin.y + 12)
        panel.setFrameOrigin(startOrigin)
        panel.alphaValue = 0.0
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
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

        if store.settings.showNotchGlow {
            let thumb = item.isImage ? store.image(for: item) : nil
            notchGlow.show(
                item: item,
                thumbnail: thumb,
                overrideStyle: .copiedFromMenu,
                titleOverride: shouldAutoPaste ? "Pasted" : "Copied"
            )
        }

        hidePanel(animated: false)

        guard shouldAutoPaste else { return }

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
        if store.settings.showNotchGlow {
            let thumb = item.isImage ? store.image(for: item) : nil
            notchGlow.show(item: item, thumbnail: thumb, overrideStyle: .copiedFromMenu, titleOverride: "Copied")
        }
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

        let hostingController = NSHostingController(rootView: SettingsView(
            store: store,
            viewModel: settingsViewModel,
            onTestGlow: { [weak self] in
                self?.notchGlow.show(
                    title: "Dynamic Island Ready",
                    preview: "Glowing aura triggers whenever you copy",
                    style: .richText,
                    thumbnail: nil
                )
            }
        ))
        let window = NSWindow(contentViewController: hostingController)
        window.title = "ClipShelf Settings"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.setContentSize(NSSize(width: 560, height: 540))
        window.appearance = store.settings.theme.nsAppearance
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self

        self.settingsWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: - Keyboard Navigation

    private func handleLocalKeyDown(_ event: NSEvent) -> NSEvent? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        // 1. Handle animated 2-column PasteNow Quick Copy grid keys
        if let menuPanel = quickMenuPanel, menuPanel.isVisible, !isAnimatingQuickMenuClose, event.window == menuPanel {
            if quickMenuViewModel.isPresentingModalSheet {
                return event
            }

            let items = currentQuickMenuItems()
            let activeItem = items.first(where: { $0.id == quickMenuViewModel.activeItemID }) ?? items.first

            if event.keyCode == 53 { // Esc
                if !quickMenuViewModel.searchText.isEmpty {
                    quickMenuViewModel.searchText = ""
                } else {
                    hideQuickMenu()
                }
                return nil
            }
            if flags.isEmpty {
                let isGrid = quickMenuViewModel.selectedTab.isGridLayout
                switch event.keyCode {
                case 123: // Left
                    guard isGrid, quickMenuViewModel.searchText.isEmpty else { return event }
                    quickMenuViewModel.moveSelection(delta: -1, in: items)
                    return nil
                case 124: // Right
                    guard isGrid, quickMenuViewModel.searchText.isEmpty else { return event }
                    quickMenuViewModel.moveSelection(delta: 1, in: items)
                    return nil
                case 125: // Down
                    quickMenuViewModel.moveSelection(delta: isGrid ? 2 : 1, in: items)
                    return nil
                case 126: // Up
                    quickMenuViewModel.moveSelection(delta: isGrid ? -2 : -1, in: items)
                    return nil
                default:
                    break
                }
            }
            if event.keyCode == 36 || event.keyCode == 76 { // Return
                if let item = activeItem {
                    handleQuickMenuSelection(item, asPlainText: flags == .option)
                }
                return nil
            }
            if flags == .command {
                let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
                if let digit = Int(key), (1...9).contains(digit) {
                    let idx = digit - 1
                    if idx < items.count {
                        handleQuickMenuSelection(items[idx], asPlainText: false)
                    }
                    return nil
                }
                switch key {
                case "f":
                    quickMenuViewModel.focusSearchTrigger += 1
                    return nil
                case "p":
                    if let item = activeItem {
                        withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                            store.togglePin(item)
                        }
                    }
                    return nil
                case "e":
                    if let item = activeItem {
                        quickMenuViewModel.editingDraft = ClipEditDraft(item: item)
                    }
                    return nil
                case ",":
                    hideQuickMenu(animated: false)
                    openSettingsWindow()
                    return nil
                default:
                    break
                }
                if event.keyCode == 51, let item = activeItem { // ⌘Delete
                    withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                        store.delete(item)
                    }
                    return nil
                }
            }
            return event
        }

        // 2. Handle full floating panel keys
        guard let panel, panel.isVisible, !isAnimatingClose, event.window == panel else {
            return event
        }

        if viewModel.isPresentingModalSheet {
            return event
        }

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

        if event.keyCode == 53 {
            if !viewModel.searchText.isEmpty {
                viewModel.searchText = ""
            } else {
                hidePanel()
            }
            return nil
        }

        if event.keyCode == 125 && flags.isEmpty {
            withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                viewModel.moveSelection(delta: 1, in: visibleItems)
            }
            return nil
        }

        if event.keyCode == 126 && flags.isEmpty {
            withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                viewModel.moveSelection(delta: -1, in: visibleItems)
            }
            return nil
        }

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
                    withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                        store.togglePin(item)
                    }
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
                    withAnimation(DesignMetrics.snappySpring(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)) {
                        store.delete(item)
                    }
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
        if resigningWindow === quickMenuPanel {
            if !quickMenuViewModel.isPinnedOpen && !quickMenuViewModel.isPresentingModalSheet {
                hideQuickMenu()
            }
        } else if resigningWindow === panel, !viewModel.isPresentingModalSheet {
            hidePanel()
        }
    }
}
