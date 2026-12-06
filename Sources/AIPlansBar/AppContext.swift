import Foundation

/// Shared state container. Lives for the lifetime of the app and is accessed by
/// both the AppDelegate (which owns the status items) and the SwiftUI Settings
/// scene.
@MainActor
final class AppContext {
    static let shared = AppContext()
    let settings: SettingsStore
    let usageStore: UsageStore

    private init() {
        let settings = SettingsStore()
        self.settings = settings
        self.usageStore = UsageStore(settings: settings)
    }
}
