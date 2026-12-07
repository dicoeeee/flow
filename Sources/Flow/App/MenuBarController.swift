import AppKit
import SwiftUI
import FlowCore

@MainActor final class MenuBarController: NSObject, NSPopoverDelegate {
    private let store: FlowStore
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private struct IconKey: Hashable {
        let symbol: String
        let dark: Bool
    }
    private let navigation = PanelNavigation()
    private var images: [IconKey: NSImage] = [:]
    private var panelInputMonitor: Any?
    private var previousPhase: FlowPhase?
    private var previousTitle: String?
    private var appearanceChange: NSKeyValueObservation?
    private lazy var panelContent: NSHostingController<MainPanelView> = {
        let root = MainPanelView(store: store, copy: { markdown in
            NSPasteboard.general.clearContents()
            return NSPasteboard.general.setString(markdown, forType: .string)
        }, navigation: navigation, close: { [weak self] in self?.closePanel() },
                                 quit: { NSApp.terminate(nil) })
        let host = NSHostingController(rootView: root)
        host.sizingOptions = [.preferredContentSize]
        return host
    }()

    init(store: FlowStore) {
        self.store = store
        super.init()
        item.autosaveName = "Flow"
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
            button.setAccessibilityLabel("Flow")
        }
        popover.behavior = .transient
        // Extend the panel surface into the arrow. AppKit keeps controls inside the safe area.
        popover.hasFullSizeContent = true
        popover.delegate = self
        applyMotionPreference()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(applyMotionPreference),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        appearanceChange = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in
                guard let self else { return }
                self.popover.appearance = NSApp.effectiveAppearance
                if let button = self.item.button { self.installIcon(for: self.store.phase, on: button) }
            }
        }
        observeStatus()
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            let open = menu.addItem(withTitle: "打开 Flow", action: #selector(openPanel), keyEquivalent: "")
            open.target = self
            menu.addItem(.separator())
            let quit = menu.addItem(withTitle: "退出 Flow", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            quit.target = NSApp
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else if popover.isShown { closePanel() } else { openPanel() }
    }

    @objc func openPanel() {
        guard let button = item.button else { return }
        // A status-bar window may follow the wallpaper contrast instead of the app appearance.
        popover.appearance = NSApp.effectiveAppearance
        store.onPanelOpened()
        if !popover.isShown {
            panelContent.rootView.panelVisible = true
            if popover.contentViewController == nil { popover.contentViewController = panelContent }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func closePanel() { popover.performClose(nil) }

    func popoverDidShow(_ notification: Notification) {
        panelInputMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            guard let self, let window = event.window, window === self.panelContent.view.window else { return event }
            if event.type == .leftMouseDown {
                if !window.isKeyWindow { window.makeKey() }
                return event
            }
            guard self.navigation.reviewing, event.keyCode == 53 else { return event }
            if let field = event.window?.firstResponder as? NSTextView, field.hasMarkedText() { return event }
            self.navigation.reviewing = false
            return nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let panelInputMonitor { NSEvent.removeMonitor(panelInputMonitor); self.panelInputMonitor = nil }
        navigation.reviewing = false
        if !popover.isShown { panelContent.rootView.panelVisible = false }
    }

    @objc private func applyMotionPreference() {
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func observeStatus() {
        let (phase, seconds) = withObservationTracking { (store.phase, store.seconds) } onChange: { [weak self] in
            Task { @MainActor in self?.observeStatus() }
        }
        renderStatus(phase: phase, seconds: seconds)
    }

    private func renderStatus(phase: FlowPhase, seconds: Int) {
        guard let button = item.button else { return }
        if phase == .focusing && (previousPhase == .idle || previousPhase == .breakCompleted) { closePanel() }
        if phase != previousPhase {
            installIcon(for: phase, on: button)
            previousPhase = phase
            previousTitle = nil
        }
        let title: String
        switch phase {
        case .idle: title = ""
        case .breakCompleted: title = " " + phase.label
        default: title = " " + clockText(seconds: seconds, overtime: phase.stage == .flowOvertime)
        }
        guard title != previousTitle else { return }
        previousTitle = title
        button.title = title
        button.toolTip = phase == .idle ? "Flow" : phase.label + title
    }

    private func installIcon(for phase: FlowPhase, on button: NSStatusBarButton) {
        let symbol: String
        switch phase {
        case .idle: symbol = "circle.lefthalf.filled"
        case .focusing: symbol = "timer"
        case .flowOvertime: symbol = "circle.circle"
        case .breaking: symbol = "leaf"
        case .breakCompleted: symbol = "checkmark.circle"
        case .paused: symbol = "pause.circle"
        }
        // Let the status bar draw both the symbol and the time against its actual backdrop.
        let key = IconKey(symbol: symbol, dark: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        if images[key] == nil, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: phase.label) {
            image.isTemplate = true
            images[key] = image
        }
        button.image = images[key]
    }
}
