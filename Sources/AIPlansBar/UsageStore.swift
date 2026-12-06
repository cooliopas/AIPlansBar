import AIPlansBarCore
import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class UsageStore {
    static let trackedProviders: [UsageProvider] = [.claude, .codex, .gemini]

    var snapshots: [UsageProvider: UsageSnapshot] = [:]
    var errors: [UsageProvider: String] = [:]
    var isRefreshing: Bool = false
    var lastRefresh: Date?

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let usageFetcher = UsageFetcher()
    @ObservationIgnored private let claudeFetcher = ClaudeUsageFetcher(runtime: .app, dataSource: .auto)
    @ObservationIgnored private var refreshTimer: DispatchSourceTimer?
    @ObservationIgnored private var activeRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var wakeRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var isPausedForSleep = false
    @ObservationIgnored private var consecutiveFailures: [UsageProvider: Int] = [:]
    @ObservationIgnored private var skippedBackgroundTicks: [UsageProvider: Int] = [:]

    init(settings: SettingsStore) {
        self.settings = settings
        self.settings.onRefreshFrequencyChange = { [weak self] in
            self?.rescheduleTimerIfActive()
        }
    }

    func start() {
        guard !self.isStarted else { return }
        self.isStarted = true
        self.isPausedForSleep = false
        self.installWorkspaceObservers()
        self.scheduleTimer()
        self.triggerRefresh(interaction: .background, phase: .startup)
    }

    func stop() {
        self.isStarted = false
        self.cancelTimer()
        self.wakeRefreshTask?.cancel()
        self.wakeRefreshTask = nil
        self.activeRefreshTask?.cancel()
        self.activeRefreshTask = nil
        self.removeWorkspaceObservers()
    }

    func refreshNow() {
        self.consecutiveFailures.removeAll()
        self.skippedBackgroundTicks.removeAll()
        self.triggerRefresh(interaction: .userInitiated, phase: .regular)
    }

    func refresh(
        interaction: ProviderInteraction = .background,
        phase: ProviderRefreshPhase = .regular) async
    {
        guard !self.isRefreshing else { return }
        self.isRefreshing = true
        var succeededCount = 0
        defer {
            self.isRefreshing = false
            if !Task.isCancelled, succeededCount > 0 {
                self.lastRefresh = Date()
            }
        }

        let providersToFetch = self.selectProviders(for: interaction)
        guard !providersToFetch.isEmpty else { return }

        let env = ProcessInfo.processInfo.environment
        let usageFetcher = self.usageFetcher
        let claudeFetcher = self.claudeFetcher

        await ProviderInteractionContext.$current.withValue(interaction) {
            await ProviderRefreshContext.$current.withValue(phase) {
                await withTaskGroup(of: (UsageProvider, ProviderFetchOutcome).self) { group in
                    for provider in providersToFetch {
                        let context = Self.makeFetchContext(
                            for: provider,
                            env: env,
                            usageFetcher: usageFetcher,
                            claudeFetcher: claudeFetcher)
                        group.addTask {
                            let descriptor = ProviderDescriptorRegistry.descriptor(for: provider)
                            let outcome = await descriptor.fetchOutcome(context: context)
                            return (provider, outcome)
                        }
                    }

                    for await (provider, outcome) in group {
                        guard !Task.isCancelled else { break }
                        if self.apply(outcome: outcome, for: provider) {
                            succeededCount += 1
                        }
                    }
                }
            }
        }
    }

    func weeklyPercent(for provider: UsageProvider) -> Double? {
        guard let snapshot = self.snapshots[provider] else { return nil }
        let window = snapshot.secondary ?? snapshot.primary
        guard let usedPercent = window?.usedPercent else { return nil }
        return min(100, max(0, 100 - usedPercent))
    }

    func availableResetCreditsCount(for provider: UsageProvider, at now: Date = Date()) -> Int {
        self.snapshots[provider]?.resetCredits?.availableCount(at: now) ?? 0
    }

    static func formatMenubarTitle(weeklyPercent: Double?, availableResetCredits: Int) -> String {
        guard let weeklyPercent else { return " —" }
        let rounded = Int(weeklyPercent.rounded())
        if rounded < 10, availableResetCredits > 0 {
            return " \(rounded)% · +\(availableResetCredits)"
        }
        return " \(rounded)%"
    }

    // MARK: - Scheduling & sleep awareness

    private func triggerRefresh(
        interaction: ProviderInteraction = .background,
        phase: ProviderRefreshPhase = .regular)
    {
        guard !self.isRefreshing else { return }
        self.activeRefreshTask = Task { [weak self] in
            defer { self?.activeRefreshTask = nil }
            await self?.refresh(interaction: interaction, phase: phase)
        }
    }

    private func selectProviders(for interaction: ProviderInteraction) -> [UsageProvider] {
        guard interaction == .background else {
            return Self.trackedProviders
        }
        var selected: [UsageProvider] = []
        for provider in Self.trackedProviders {
            let failures = self.consecutiveFailures[provider] ?? 0
            if failures >= 2 {
                let skipTarget = min(4, failures - 1)
                let skipped = self.skippedBackgroundTicks[provider] ?? 0
                if skipped < skipTarget {
                    self.skippedBackgroundTicks[provider] = skipped + 1
                    continue
                }
                self.skippedBackgroundTicks[provider] = 0
            }
            selected.append(provider)
        }
        return selected
    }

    private func rescheduleTimerIfActive() {
        guard self.isStarted, !self.isPausedForSleep else { return }
        self.scheduleTimer()
    }

    private func scheduleTimer(initialDelay: TimeInterval? = nil) {
        self.cancelTimer()
        let interval = self.settings.refreshFrequency.seconds
        let firstFire = max(2, initialDelay ?? interval)
        // Generous leeway lets macOS coalesce timer wakeups with other system work (App Nap friendly).
        let leewaySeconds = max(5, Int(interval * 0.25))
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(
            deadline: .now() + firstFire,
            repeating: interval,
            leeway: .seconds(leewaySeconds))
        timer.setEventHandler { [weak self] in
            guard let self, self.isStarted, !self.isPausedForSleep else { return }
            self.triggerRefresh(interaction: .background, phase: .regular)
        }
        timer.resume()
        self.refreshTimer = timer
    }

    private func cancelTimer() {
        self.refreshTimer?.setEventHandler {}
        self.refreshTimer?.cancel()
        self.refreshTimer = nil
    }

    private func installWorkspaceObservers() {
        self.removeWorkspaceObservers()
        let center = NSWorkspace.shared.notificationCenter

        let willSleepToken = center.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main)
        { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSleep(cancelInFlight: true)
            }
        }
        self.workspaceObservers.append(willSleepToken)

        let screenSleepToken = center.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main)
        { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSleep(cancelInFlight: false)
            }
        }
        self.workspaceObservers.append(screenSleepToken)

        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
        ]
        for name in wakeNames {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleWake()
                }
            }
            self.workspaceObservers.append(token)
        }
    }

    private func removeWorkspaceObservers() {
        let center = NSWorkspace.shared.notificationCenter
        for token in self.workspaceObservers {
            center.removeObserver(token)
        }
        self.workspaceObservers.removeAll()
    }

    private func handleSleep(cancelInFlight: Bool) {
        guard self.isStarted else { return }
        self.isPausedForSleep = true
        self.cancelTimer()
        self.wakeRefreshTask?.cancel()
        self.wakeRefreshTask = nil
        if cancelInFlight {
            self.activeRefreshTask?.cancel()
            self.activeRefreshTask = nil
        }
    }

    private func handleWake() {
        guard self.isStarted else { return }
        self.isPausedForSleep = false
        self.consecutiveFailures.removeAll()
        self.skippedBackgroundTicks.removeAll()

        let interval = self.settings.refreshFrequency.seconds
        let elapsed = self.lastRefresh.map { Date().timeIntervalSince($0) }
        let isStale = elapsed.map { $0 >= interval } ?? true

        if isStale {
            self.scheduleTimer()
            // Brief grace delay after wake so Wi-Fi and Keychain settle before polling.
            self.wakeRefreshTask?.cancel()
            self.wakeRefreshTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self, self.isStarted, !self.isPausedForSleep else { return }
                self.triggerRefresh(interaction: .background, phase: .regular)
            }
        } else if let elapsed {
            self.scheduleTimer(initialDelay: max(2, interval - elapsed))
        } else {
            self.scheduleTimer()
        }
    }

    // MARK: - Outcome handling

    @discardableResult
    private func apply(outcome: ProviderFetchOutcome, for provider: UsageProvider) -> Bool {
        switch outcome.result {
        case let .success(result):
            self.consecutiveFailures[provider] = 0
            self.skippedBackgroundTicks[provider] = 0
            let previous = self.snapshots[provider]
            self.snapshots[provider] = result.usage
            self.errors.removeValue(forKey: provider)
            for kind in Self.resetEvents(previous: previous, current: result.usage) {
                CelebrationNotifier.celebrate(provider: provider, kind: kind)
            }
            return true
        case let .failure(error):
            if error is CancellationError { return false }
            self.consecutiveFailures[provider] = (self.consecutiveFailures[provider] ?? 0) + 1
            self.errors[provider] = error.localizedDescription
            return false
        }
    }

    /// A reset event is a clear transition from "noticeable usage" to "near zero"
    /// on the weekly (secondary) window. Session resets are intentionally ignored.
    /// We require a prior snapshot so the first fetch never triggers celebration.
    private static func resetEvents(previous: UsageSnapshot?, current: UsageSnapshot) -> [ResetKind] {
        guard let previous, let before = previous.secondary, let after = current.secondary else { return [] }
        let usedBeforeThreshold: Double = 30
        let usedAfterThreshold: Double = 5
        guard before.usedPercent >= usedBeforeThreshold, after.usedPercent <= usedAfterThreshold else { return [] }
        return [.weekly]
    }

    private nonisolated static func makeFetchContext(
        for provider: UsageProvider,
        env: [String: String],
        usageFetcher: UsageFetcher,
        claudeFetcher: ClaudeUsageFetcher) -> ProviderFetchContext
    {
        var builder = ProviderSettingsSnapshotBuilder(
            debugMenuEnabled: false,
            debugKeepCLISessionsAlive: false)
        switch provider {
        case .claude:
            builder.claude = ProviderSettingsSnapshot.ClaudeProviderSettings(usageDataSource: .auto)
        case .codex:
            builder.codex = ProviderSettingsSnapshot.CodexProviderSettings(usageDataSource: .auto)
        case .gemini:
            break
        }
        return ProviderFetchContext(
            runtime: .app,
            sourceMode: .auto,
            includeCredits: false,
            verbose: false,
            env: env,
            settings: builder.build(),
            fetcher: usageFetcher,
            claudeFetcher: claudeFetcher)
    }
}
