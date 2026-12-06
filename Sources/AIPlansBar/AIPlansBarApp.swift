import AIPlansBarCore
import SwiftUI

@main
struct AIPlansBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            PreferencesView()
                .environment(AppContext.shared.settings)
                .environment(AppContext.shared.usageStore)
        }
    }
}
