import AIPlansBarCore
import Foundation
import UserNotifications

@MainActor
enum CelebrationNotifier {
    static func celebrate(provider: UsageProvider, kind: ResetKind) {
        Task { @MainActor in
            guard await self.ensureAuthorization() else { return }
            let content = UNMutableNotificationContent()
            content.title = String(
                format: L("%@ limit reset! 🎉"),
                ProviderInfo.displayName(provider))
            content.body = kind.body(for: provider)
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: "celebration-\(provider.rawValue)-\(kind.rawValue)-\(UUID().uuidString)",
                content: content,
                trigger: nil)
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    /// Fires a sample notification so the user can preview what the celebration looks like.
    static func preview() {
        self.celebrate(provider: .claude, kind: .weekly)
    }

    private static func ensureAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        @unknown default:
            return false
        }
    }
}

enum ResetKind: String {
    case session
    case weekly

    fileprivate func body(for provider: UsageProvider) -> String {
        let providerName = ProviderInfo.displayName(provider)
        switch self {
        case .session:
            return String(
                format: L("Your %@ session window is back to 100%%."),
                providerName)
        case .weekly:
            return String(
                format: L("Your %@ weekly limit is back to 100%%."),
                providerName)
        }
    }
}
