import AIPlansBarCore
import AppKit

enum ProviderInfo {
    static func displayName(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude: "Claude"
        case .codex: "Codex"
        case .gemini: "Gemini"
        }
    }

    static func sessionLabel(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude, .codex, .gemini: L("5 hour")
        }
    }

    static func weeklyLabel(_ provider: UsageProvider) -> String {
        L("Weekly")
    }

    static func brandImageName(_ provider: UsageProvider) -> String {
        switch provider {
        case .claude: "ProviderIcon-claude"
        case .codex: "ProviderIcon-codex"
        case .gemini: "ProviderIcon-gemini"
        }
    }

    private struct IconCacheKey: Hashable {
        let provider: UsageProvider
        let size: Int
    }

    @MainActor
    private static var iconCache: [IconCacheKey: NSImage] = [:]

    /// Returns a cached template NSImage for the provider SVG at the requested square point size.
    @MainActor
    static func brandImage(for provider: UsageProvider, size: Int) -> NSImage? {
        let key = IconCacheKey(provider: provider, size: size)
        if let cached = self.iconCache[key] {
            return cached
        }
        let name = self.brandImageName(provider)
        guard let url = Bundle.module.url(forResource: name, withExtension: "svg"),
              let image = NSImage(contentsOf: url)
        else {
            return nil
        }
        image.isTemplate = true
        image.size = NSSize(width: size, height: size)
        self.iconCache[key] = image
        return image
    }
}
