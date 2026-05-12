import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_: Notification) {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.windowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil)
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard let newKey = notification.object as? NSWindow else { return }
        guard Self.isMenuBarExtraWindow(newKey) else { return }
        for window in NSApp.windows
            where window !== newKey
            && window.isVisible
            && Self.isMenuBarExtraWindow(window)
        {
            window.orderOut(nil)
        }
    }

    private static func isMenuBarExtraWindow(_ window: NSWindow) -> Bool {
        let cls = String(describing: type(of: window))
        return cls.contains("MenuBarExtra")
    }
}
