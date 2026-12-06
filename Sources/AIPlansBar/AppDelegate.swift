import AIPlansBarCore
import AppKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controllers: [StatusItemController] = []

    func applicationDidFinishLaunching(_: Notification) {
        UNUserNotificationCenter.current().delegate = self

        let ctx = AppContext.shared
        self.controllers = UsageStore.trackedProviders.map { provider in
            StatusItemController(
                provider: provider,
                usageStore: ctx.usageStore,
                settings: ctx.settings,
                onWillOpen: { [weak self] opening in
                    self?.closeOtherPopovers(except: opening)
                })
        }
        ctx.usageStore.start()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(self.windowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil)
    }

    func applicationWillTerminate(_: Notification) {
        AppContext.shared.usageStore.stop()
        TTYCommandRunner.terminateActiveProcessesForAppShutdown()
        for controller in self.controllers {
            controller.tearDown()
        }
        self.controllers.removeAll()
    }

    private func closeOtherPopovers(except opening: UsageProvider) {
        for controller in self.controllers where controller.provider != opening {
            controller.closePopover()
        }
    }

    /// LSUIElement apps don't auto-activate, so bring any titled window (Settings, alerts)
    /// to the front when it becomes key.
    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        guard window.styleMask.contains(.titled) else { return }
        NSApp.activate()
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void)
    {
        completionHandler([.banner, .sound])
    }
}
