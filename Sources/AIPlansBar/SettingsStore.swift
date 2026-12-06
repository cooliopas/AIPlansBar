import Foundation
import Observation
import ServiceManagement

enum RefreshFrequency: String, CaseIterable, Identifiable {
    case oneMinute = "1m"
    case fiveMinutes = "5m"
    case fifteenMinutes = "15m"
    case thirtyMinutes = "30m"

    var id: String { self.rawValue }

    var seconds: TimeInterval {
        switch self {
        case .oneMinute: 60
        case .fiveMinutes: 300
        case .fifteenMinutes: 900
        case .thirtyMinutes: 1800
        }
    }

    var displayName: String {
        switch self {
        case .oneMinute: L("Every minute")
        case .fiveMinutes: L("Every 5 minutes")
        case .fifteenMinutes: L("Every 15 minutes")
        case .thirtyMinutes: L("Every 30 minutes")
        }
    }
}

@MainActor
@Observable
final class SettingsStore {
    private enum Keys {
        static let launchAtLogin = "launchAtLogin"
        static let refreshFrequency = "refreshFrequency"
    }

    @ObservationIgnored
    var onRefreshFrequencyChange: (@MainActor () -> Void)?

    var launchAtLogin: Bool {
        didSet {
            guard self.launchAtLogin != oldValue else { return }
            UserDefaults.standard.set(self.launchAtLogin, forKey: Keys.launchAtLogin)
            self.applyLaunchAtLogin()
        }
    }

    var refreshFrequency: RefreshFrequency {
        didSet {
            guard self.refreshFrequency != oldValue else { return }
            UserDefaults.standard.set(self.refreshFrequency.rawValue, forKey: Keys.refreshFrequency)
            self.onRefreshFrequencyChange?()
        }
    }

    init() {
        let defaults = UserDefaults.standard
        self.launchAtLogin = defaults.bool(forKey: Keys.launchAtLogin)
        let raw = defaults.string(forKey: Keys.refreshFrequency) ?? RefreshFrequency.fiveMinutes.rawValue
        self.refreshFrequency = RefreshFrequency(rawValue: raw) ?? .fiveMinutes
    }

    private func applyLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if self.launchAtLogin {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled {
                    try service.unregister()
                }
            }
        } catch {
            // Surface failure silently for now; logged in next iteration.
        }
    }
}
