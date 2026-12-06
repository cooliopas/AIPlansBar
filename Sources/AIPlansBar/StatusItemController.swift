import AIPlansBarCore
import AppKit
import Observation
import SwiftUI

@MainActor
final class StatusItemController: NSObject {
    let provider: UsageProvider
    private let usageStore: UsageStore
    private let settings: SettingsStore
    private let onWillOpen: (UsageProvider) -> Void
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var globalEventMonitor: Any?
    private var lastRenderedTitle: String = ""
    private var isTornDown = false

    init(
        provider: UsageProvider,
        usageStore: UsageStore,
        settings: SettingsStore,
        onWillOpen: @escaping (UsageProvider) -> Void)
    {
        self.provider = provider
        self.usageStore = usageStore
        self.settings = settings
        self.onWillOpen = onWillOpen
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        self.configurePopover()
        self.configureButton()
        self.observeUsage()
    }

    func closePopover() {
        if self.popover.isShown {
            self.popover.performClose(nil)
        }
    }

    /// Status items must be removed manually; without this they linger in the menubar
    /// until process exit. Call before releasing the controller.
    func tearDown() {
        self.isTornDown = true
        self.removeGlobalMonitor()
        self.popover.performClose(nil)
        self.popover.contentViewController = nil
        NSStatusBar.system.removeStatusItem(self.statusItem)
    }

    // MARK: - Configuration

    private func configurePopover() {
        self.popover.behavior = .transient
        self.popover.animates = true
        self.popover.delegate = self
    }

    /// Build the SwiftUI hosting controller lazily when opening the popover and release it
    /// on close so no SwiftUI tree, TimelineView timer, or CoreAnimation layer stays alive idle.
    private func mountPopoverContent() {
        let card = CardHost(
            provider: self.provider,
            onDismiss: { [weak self] in
                self?.closePopover()
            })
            .environment(self.usageStore)
            .environment(self.settings)
        let host = NSHostingController(rootView: card)
        host.sizingOptions = [.preferredContentSize]
        self.popover.contentViewController = host
    }

    private func configureButton() {
        guard let button = self.statusItem.button else { return }
        button.target = self
        button.action = #selector(self.togglePopover(_:))
        button.imagePosition = .imageLeading
        button.image = ProviderInfo.brandImage(for: self.provider, size: 16)
        self.lastRenderedTitle = " —"
        button.title = self.lastRenderedTitle
    }

    // MARK: - Observation

    private func observeUsage() {
        guard !self.isTornDown else { return }
        withObservationTracking {
            _ = self.usageStore.snapshots[self.provider]
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isTornDown else { return }
                self.observeUsage()
            }
        }
        self.refreshLabel()
    }

    private func refreshLabel() {
        let nextTitle = UsageStore.formatMenubarTitle(
            weeklyPercent: self.usageStore.weeklyPercent(for: self.provider),
            availableResetCredits: self.usageStore.availableResetCreditsCount(for: self.provider))
        guard nextTitle != self.lastRenderedTitle, let button = self.statusItem.button else { return }
        self.lastRenderedTitle = nextTitle
        button.title = nextTitle
    }

    // MARK: - Click handling

    @objc private func togglePopover(_: Any?) {
        if self.popover.isShown {
            self.popover.performClose(nil)
        } else {
            guard let button = self.statusItem.button else { return }
            self.onWillOpen(self.provider)
            self.mountPopoverContent()
            self.popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    // MARK: - Event monitoring

    /// `.transient` dismisses on clicks inside the app (other controls, status items), but
    /// clicks on the desktop or other apps are global events. We install a global monitor
    /// to catch those and close the popover.
    private func installGlobalMonitor() {
        self.removeGlobalMonitor()
        self.globalEventMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.popover.performClose(nil)
            }
        }
    }

    private func removeGlobalMonitor() {
        if let monitor = self.globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            self.globalEventMonitor = nil
        }
    }
}

// MARK: - NSPopoverDelegate

extension StatusItemController: NSPopoverDelegate {
    func popoverDidShow(_: Notification) {
        self.installGlobalMonitor()
    }

    func popoverDidClose(_: Notification) {
        // Guard against rapid reopen during close animation so we don't wipe the new popover.
        guard !self.popover.isShown else { return }
        self.removeGlobalMonitor()
        // Release the SwiftUI hosting controller while closed to drop view graph,
        // TimelineView timers, and backing layers from memory.
        self.popover.contentViewController = nil
    }
}

// MARK: - Card host

private struct CardHost: View {
    @Environment(UsageStore.self) private var usageStore
    let provider: UsageProvider
    let onDismiss: () -> Void

    var body: some View {
        MenuCardView(
            provider: self.provider,
            snapshot: self.usageStore.snapshots[self.provider],
            error: self.usageStore.errors[self.provider],
            isRefreshing: self.usageStore.isRefreshing,
            lastRefresh: self.usageStore.lastRefresh,
            onRefresh: { self.usageStore.refreshNow() },
            onOpenSettings: self.onDismiss)
    }
}
