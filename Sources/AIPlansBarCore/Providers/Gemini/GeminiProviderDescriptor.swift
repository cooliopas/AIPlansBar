import Foundation

public enum GeminiProviderDescriptor {
    public static let descriptor: ProviderDescriptor = Self.makeDescriptor()

    static func makeDescriptor() -> ProviderDescriptor {
        ProviderDescriptor(
            id: .gemini,
            metadata: ProviderMetadata(
                id: .gemini,
                displayName: "Gemini",
                sessionLabel: "5 hour",
                weeklyLabel: "Weekly",
                opusLabel: nil,
                supportsOpus: false,
                supportsCredits: false,
                creditsHint: "",
                toggleTitle: "Show Gemini usage",
                cliName: "agy",
                defaultEnabled: true,
                isPrimaryProvider: true,
                usesAccountFallback: false,
                dashboardURL: "https://antigravity.google",
                statusPageURL: nil),
            branding: ProviderBranding(
                iconStyle: .gemini,
                iconResourceName: "ProviderIcon-gemini",
                color: ProviderColor(red: 171 / 255, green: 135 / 255, blue: 234 / 255)),
            tokenCost: ProviderTokenCostConfig(
                supportsTokenCost: false,
                noDataMessage: { "Gemini cost summary is not supported." }),
            fetchPlan: ProviderFetchPlan(
                sourceModes: [.auto, .cli],
                pipeline: ProviderFetchPipeline(resolveStrategies: { _ in
                    [GeminiCLIFetchStrategy()]
                })),
            cli: ProviderCLIConfig(
                name: "agy",
                aliases: ["gemini"],
                versionDetector: { ProviderVersionDetector.antigravityVersion() }))
    }
}

struct GeminiCLIFetchStrategy: ProviderFetchStrategy {
    let id: String = "gemini.agy-cli"
    let kind: ProviderFetchKind = .cli

    func isAvailable(_: ProviderFetchContext) async -> Bool {
        true
    }

    func fetch(_ context: ProviderFetchContext) async throws -> ProviderFetchResult {
        let snapshot = try await GeminiUsageFetcher.fetchUsage(environment: context.env)
        return self.makeResult(
            usage: snapshot,
            sourceLabel: "agy-cli")
    }

    func shouldFallback(on _: Error, context _: ProviderFetchContext) -> Bool {
        false
    }
}
