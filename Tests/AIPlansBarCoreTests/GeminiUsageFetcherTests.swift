@testable import AIPlansBarCore
import Foundation
import Testing

struct GeminiUsageFetcherTests {
    @Test func parsesStandardAgyUsageJSON() throws {
        let json = """
        {
          "conversation_id": "",
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "buckets": [
                    {
                      "id": "gemini-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 0.97,
                      "reset_time": "2026-12-12T23:45:13Z"
                    },
                    {
                      "id": "gemini-5h",
                      "name": "Five Hour Limit Remaining",
                      "window": "5h",
                      "remaining_fraction": 0.94,
                      "reset_time": "2026-12-06T20:55:22Z"
                    }
                  ]
                },
                {
                  "name": "Claude and GPT models",
                  "buckets": [
                    {
                      "id": "3p-weekly",
                      "window": "weekly",
                      "remaining_fraction": 1,
                      "reset_time": "1970-01-01T00:00:00Z"
                    }
                  ]
                }
              ]
            }
          }
        }
        """

        let snapshot = try GeminiUsageFetcher.parse(stdout: json)
        #expect(snapshot.identity?.providerID == .gemini)
        #expect(snapshot.primary?.windowMinutes == 300)
        #expect(snapshot.secondary?.windowMinutes == 10080)
        #expect(abs((snapshot.primary?.usedPercent ?? -1) - 6.0) < 0.001)
        #expect(abs((snapshot.secondary?.usedPercent ?? -1) - 3.0) < 0.001)
        #expect(snapshot.primary?.resetsAt != nil)
        #expect(snapshot.secondary?.resetsAt != nil)
    }

    @Test func ignoresEpochResetTimestampForUntouchedBucket() throws {
        let json = """
        {
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "buckets": [
                    {
                      "id": "gemini-weekly",
                      "window": "weekly",
                      "remaining_fraction": 1.0,
                      "reset_time": "1970-01-01T00:00:00Z"
                    }
                  ]
                }
              ]
            }
          }
        }
        """

        let snapshot = try GeminiUsageFetcher.parse(stdout: json)
        #expect(snapshot.primary == nil)
        #expect(snapshot.secondary?.usedPercent == 0.0)
        #expect(snapshot.secondary?.resetsAt == nil)
        #expect(snapshot.secondary?.resetDescription == nil)
    }

    @Test func extractsJSONWithLeadingAndTrailingNoise() throws {
        let noisy = """
        Fetching usage...
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-5h","window":"5h","remaining_fraction":0.5,"reset_time":"2026-12-06T20:55:22.123Z"}]}]}}}
        Notice: update available
        """

        let snapshot = try GeminiUsageFetcher.parse(stdout: noisy)
        #expect(abs((snapshot.primary?.usedPercent ?? -1) - 50.0) < 0.001)
        #expect(snapshot.primary?.resetsAt != nil)
    }

    @Test func missingAgySurfacesCliNotInstalledError() async {
        let context = ProviderFetchContext(
            runtime: .app,
            sourceMode: .auto,
            includeCredits: false,
            verbose: false,
            env: ["ANTIGRAVITY_CLI_PATH": "/nonexistent/agy-binary"],
            settings: nil,
            fetcher: UsageFetcher(environment: [:]),
            claudeFetcher: ClaudeUsageFetcher(environment: [:]))
        let outcome = await ProviderDescriptorRegistry.descriptor(for: .gemini).fetchOutcome(context: context)
        if case let .failure(error) = outcome.result {
            #expect(error is GeminiUsageError)
        } else {
            Issue.record("Expected GeminiUsageError.cliNotInstalled")
        }
    }

    @Test func subprocessCancellationDoesNotHang() async {
        let start = Date()
        let task = Task {
            try await SubprocessRunner.run(
                binary: "/bin/sleep",
                arguments: ["30"],
                environment: [:],
                timeout: 30,
                label: "sleep-cancel-test")
        }
        try? await Task.sleep(for: .milliseconds(150))
        task.cancel()
        _ = try? await task.value
        let elapsed = Date().timeIntervalSince(start)
        #expect(elapsed < 3.0)
    }

    @Test func rejectsNonSuccessStatus() {
        let json = #"{"status":"ERROR","response":"Please sign in first."}"#
        #expect(throws: GeminiUsageError.self) {
            _ = try GeminiUsageFetcher.parse(stdout: json)
        }
    }

    @Test func ephemeralSessionHasNoDiskStores() {
        let config = EphemeralURLSession.shared.configuration
        #expect(config.urlCache == nil)
        #expect(config.httpCookieStorage == nil)
        #expect(config.urlCredentialStorage == nil)
        #expect(config.httpShouldSetCookies == false)
        #expect(config.timeoutIntervalForResource == 60)
    }

    @Test func registryRegistersAllThreeProviders() {
        let ids = Set(ProviderDescriptorRegistry.all.map(\.id))
        #expect(ids == Set([.claude, .codex, .gemini]))
    }
}
