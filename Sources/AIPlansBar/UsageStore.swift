import AIPlansBarCore
import Foundation
import Observation

@MainActor
@Observable
final class UsageStore {
    var snapshots: [UsageProvider: UsageSnapshot] = [:]
    var errors: [UsageProvider: String] = [:]
    var isRefreshing: Bool = false
    var lastRefresh: Date?

    private let settings: SettingsStore
    private var timerTask: Task<Void, Never>?
    private let browserDetection = BrowserDetection()
    private let usageFetcher = UsageFetcher()

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func start() {
        self.timerTask?.cancel()
        self.timerTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                let interval = self.settings.refreshFrequency.seconds
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stop() {
        self.timerTask?.cancel()
        self.timerTask = nil
    }

    func refresh() async {
        self.isRefreshing = true
        defer {
            self.isRefreshing = false
            self.lastRefresh = Date()
        }
        await self.fetch(provider: .claude)
        await self.fetch(provider: .codex)
    }

    func weeklyPercent(for provider: UsageProvider) -> Double? {
        guard let snapshot = self.snapshots[provider] else { return nil }
        let window = snapshot.secondary ?? snapshot.primary
        guard let usedPercent = window?.usedPercent else { return nil }
        return max(0, 100 - usedPercent)
    }

    private func fetch(provider: UsageProvider) async {
        let context = self.makeFetchContext(for: provider)
        let descriptor = ProviderDescriptorRegistry.descriptor(for: provider)
        let outcome = await descriptor.fetchOutcome(context: context)
        switch outcome.result {
        case let .success(result):
            self.snapshots[provider] = result.usage
            self.errors.removeValue(forKey: provider)
        case let .failure(error):
            self.errors[provider] = error.localizedDescription
        }
    }

    private func makeFetchContext(for provider: UsageProvider) -> ProviderFetchContext {
        let env = ProcessInfo.processInfo.environment
        let claudeFetcher = ClaudeUsageFetcher(
            browserDetection: self.browserDetection,
            environment: env,
            runtime: .app,
            dataSource: .auto)
        let snapshotBuilder = ProviderSettingsSnapshotBuilder(
            debugMenuEnabled: false,
            debugKeepCLISessionsAlive: false)
        var builder = snapshotBuilder
        switch provider {
        case .claude:
            builder.claude = ProviderSettingsSnapshot.ClaudeProviderSettings(
                usageDataSource: .auto,
                webExtrasEnabled: false,
                cookieSource: .auto,
                manualCookieHeader: nil)
        case .codex:
            builder.codex = ProviderSettingsSnapshot.CodexProviderSettings(
                usageDataSource: .auto,
                cookieSource: .auto,
                manualCookieHeader: nil)
        }
        return ProviderFetchContext(
            runtime: .app,
            sourceMode: .auto,
            includeCredits: false,
            webTimeout: 8.0,
            webDebugDumpHTML: false,
            verbose: false,
            env: env,
            settings: builder.build(),
            fetcher: self.usageFetcher,
            claudeFetcher: claudeFetcher,
            browserDetection: self.browserDetection)
    }
}
