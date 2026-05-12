import AIPlansBarCore
import SwiftUI

enum ProviderInfo {
    static func displayName(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }

    static func sessionLabel(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude: "5 hour"
        case .codex: "5 hour"
        }
    }

    static func weeklyLabel(_ provider: UsageProvider) -> String {
        "Weekly"
    }

    static func brandImageName(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude: "ProviderIcon-claude"
        case .codex: "ProviderIcon-codex"
        }
    }
}
