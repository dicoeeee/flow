import AppKit
import FlowCore

@main @MainActor final class FlowApp: NSObject, NSApplicationDelegate {
    private var store: FlowStore!
    private var menu: MenuBarController!
    private var capsule: FloatingCapsuleController!

    static func main() {
        let app = NSApplication.shared
        let delegate = FlowApp()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let source: any RemindersSource
        #if DEBUG
        if let preview = PreviewRemindersSource() { source = preview }
        else { source = EventKitRemindersAdapter() }
        #else
        source = EventKitRemindersAdapter()
        #endif
        store = FlowStore(remindersSource: source, chimePlayer: GentleChimePlayer())
        menu = MenuBarController(store: store)
        capsule = FloatingCapsuleController(store: store, openPanel: { [weak self] in self?.menu.openPanel() })
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(clockChanged), name: .NSCalendarDayChanged, object: nil)
        center.addObserver(self, selector: #selector(clockChanged), name: .NSSystemTimeZoneDidChange, object: nil)
        center.addObserver(self, selector: #selector(screensChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Sample both sides of sleep so a delayed tick cannot misdate a target across midnight.
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(clockChanged), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(clockChanged), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        menu?.openPanel()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.handleApplicationWillTerminate()
    }

    @objc nonisolated private func clockChanged() {
        // Foundation can post midnight on a worker. Preserve synchronous sampling before sleep on the main thread.
        if Thread.isMainThread {
            MainActor.assumeIsolated { store.tick() }
        } else {
            Task { @MainActor [weak self] in self?.store.tick() }
        }
    }
    @objc private func screensChanged() { capsule.restorePosition() }
}
