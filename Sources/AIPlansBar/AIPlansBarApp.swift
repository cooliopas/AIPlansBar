import AIPlansBarCore
import SwiftUI

@main
struct AIPlansBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var settings = SettingsStore()
    @State private var usageStore: UsageStore

    init() {
        let settings = SettingsStore()
        _settings = State(initialValue: settings)
        _usageStore = State(initialValue: UsageStore(settings: settings))
    }

    var body: some Scene {
        MenuBarExtra {
            self.cardView(for: .claude)
                .onAppear {
                    self.usageStore.start()
                }
        } label: {
            MenuBarLabelView(
                provider: .claude,
                weeklyPercent: self.usageStore.weeklyPercent(for: .claude))
        }
        .menuBarExtraStyle(.window)

        MenuBarExtra {
            self.cardView(for: .codex)
        } label: {
            MenuBarLabelView(
                provider: .codex,
                weeklyPercent: self.usageStore.weeklyPercent(for: .codex))
        }
        .menuBarExtraStyle(.window)

        Settings {
            PreferencesView()
                .environment(self.settings)
                .environment(self.usageStore)
        }
    }

    private func cardView(for provider: UsageProvider) -> some View {
        MenuCardView(
            provider: provider,
            snapshot: self.usageStore.snapshots[provider],
            error: self.usageStore.errors[provider],
            isRefreshing: self.usageStore.isRefreshing,
            lastRefresh: self.usageStore.lastRefresh,
            onRefresh: { Task { await self.usageStore.refresh() } })
    }
}
