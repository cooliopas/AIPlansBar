import Foundation

public enum GeminiUsageError: LocalizedError, Sendable {
    case cliNotInstalled
    case commandFailed(String)
    case parseFailed(String)
    case noQuotaData

    public var errorDescription: String? {
        switch self {
        case .cliNotInstalled:
            "Antigravity CLI (`agy`) not found. Install it and run `agy` to sign in."
        case let .commandFailed(details):
            details
        case let .parseFailed(details):
            "Could not parse Gemini usage: \(details)"
        case .noQuotaData:
            "No Gemini quota limits returned by `agy usage`."
        }
    }
}

/// Fetches Gemini quota strictly through the official unmodified `agy usage --json` CLI command.
/// Does not extract OAuth secrets, read browser cookies, or call undocumented endpoints.
public enum GeminiUsageFetcher {
    private static let log = AIPlansBarLog.logger(LogCategories.geminiProbe)
    private static let sessionWindowMinutes = 5 * 60
    private static let weeklyWindowMinutes = 7 * 24 * 60
    public static let defaultTimeoutSeconds: TimeInterval = 20.0

    public static func fetchUsage(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        timeout: TimeInterval = defaultTimeoutSeconds) async throws -> UsageSnapshot
    {
        guard let binary = BinaryLocator.resolveAntigravityBinary(env: environment) else {
            throw GeminiUsageError.cliNotInstalled
        }

        var childEnv = environment
        // Prevent passive quota checks from triggering CLI auto-updates.
        childEnv["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        // Prevent background quota probes from popping open a browser window if signed out.
        childEnv["BROWSER"] = "/usr/bin/false"
        // Ensure SSH-inherited environments do not divert `agy` away from macOS Keychain storage.
        childEnv.removeValue(forKey: "SSH_CONNECTION")
        childEnv.removeValue(forKey: "SSH_CLIENT")
        childEnv.removeValue(forKey: "SSH_TTY")
        childEnv["PATH"] = PathBuilder.effectivePATH(
            purposes: [.rpc, .nodeTooling],
            env: childEnv)

        let result: SubprocessResult
        do {
            result = try await SubprocessRunner.run(
                binary: binary,
                arguments: ["--log-file", "/dev/null", "usage", "--json"],
                environment: childEnv,
                timeout: timeout,
                label: "agy-usage")
        } catch let error as SubprocessRunnerError {
            throw Self.mapSubprocessError(error)
        }

        return try Self.parse(stdout: result.stdout)
    }

    static func parse(stdout: String, now: Date = Date()) throws -> UsageSnapshot {
        let jsonData = try Self.extractJSONPayload(from: stdout)
        let decoded: AgyUsageReport
        do {
            decoded = try JSONDecoder().decode(AgyUsageReport.self, from: jsonData)
        } catch {
            self.log.warning("Failed to decode agy usage JSON: \(error.localizedDescription)")
            throw GeminiUsageError.parseFailed("unexpected JSON format")
        }

        if let status = decoded.status, status.uppercased() != "SUCCESS" {
            let message = decoded.response?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let message, !message.isEmpty {
                throw GeminiUsageError.commandFailed(message)
            }
            throw GeminiUsageError.commandFailed("`agy usage` returned status \(status).")
        }

        guard let groups = decoded.command?.data?.groups, !groups.isEmpty else {
            throw GeminiUsageError.noQuotaData
        }

        guard let geminiGroup = Self.selectGeminiGroup(from: groups) else {
            throw GeminiUsageError.noQuotaData
        }

        var primary: RateWindow?
        var secondary: RateWindow?

        for bucket in geminiGroup.buckets {
            guard let window = Self.makeRateWindow(from: bucket) else { continue }
            if Self.isFiveHourBucket(bucket) {
                primary = window
            } else if Self.isWeeklyBucket(bucket) {
                secondary = window
            }
        }

        guard primary != nil || secondary != nil else {
            throw GeminiUsageError.noQuotaData
        }

        let identity = ProviderIdentitySnapshot(
            providerID: .gemini,
            accountEmail: nil,
            accountOrganization: nil,
            loginMethod: "Antigravity CLI")

        return UsageSnapshot(
            primary: primary,
            secondary: secondary,
            tertiary: nil,
            updatedAt: now,
            identity: identity)
    }

    private static func selectGeminiGroup(from groups: [AgyUsageGroup]) -> AgyUsageGroup? {
        if let byName = groups.first(where: { $0.name.localizedCaseInsensitiveContains("gemini") }) {
            return byName
        }
        return groups.first { group in
            group.buckets.contains { bucket in
                bucket.id?.lowercased().hasPrefix("gemini") == true
            }
        }
    }

    private static func isFiveHourBucket(_ bucket: AgyUsageBucket) -> Bool {
        if let window = bucket.window?.lowercased(), window == "5h" || window == "5-hour" || window == "session" {
            return true
        }
        if let id = bucket.id?.lowercased(), id.contains("5h") {
            return true
        }
        return bucket.name?.localizedCaseInsensitiveContains("five hour") == true
    }

    private static func isWeeklyBucket(_ bucket: AgyUsageBucket) -> Bool {
        if let window = bucket.window?.lowercased(), window == "weekly" || window == "7d" {
            return true
        }
        if let id = bucket.id?.lowercased(), id.contains("weekly") {
            return true
        }
        return bucket.name?.localizedCaseInsensitiveContains("weekly") == true
    }

    private static func makeRateWindow(from bucket: AgyUsageBucket) -> RateWindow? {
        guard let remaining = bucket.remainingFraction, remaining.isFinite else { return nil }
        let clampedRemaining = max(0.0, min(1.0, remaining))
        let usedPercent = max(0.0, min(100.0, (1.0 - clampedRemaining) * 100.0))
        let windowMinutes = Self.isFiveHourBucket(bucket)
            ? Self.sessionWindowMinutes
            : Self.weeklyWindowMinutes
        let resetDate = Self.parseResetDate(bucket.resetTime)
        let resetDescription = resetDate.map { UsageFormatter.resetDescription(from: $0) }
        return RateWindow(
            usedPercent: usedPercent,
            windowMinutes: windowMinutes,
            resetsAt: resetDate,
            resetDescription: resetDescription)
    }

    private static func parseResetDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let plainStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
        let date = (try? fractionalStyle.parse(trimmed)) ?? (try? plainStyle.parse(trimmed))
        // Untouched buckets at 100% report the Unix epoch sentinel (`1970-01-01T00:00:00Z`).
        guard let date, date.timeIntervalSince1970 > 0 else { return nil }
        return date
    }

    private static func extractJSONPayload(from stdout: String) throws -> Data {
        let trimmed = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GeminiUsageError.parseFailed("empty output from `agy usage`")
        }
        if trimmed.first == "{", trimmed.last == "}", let data = trimmed.data(using: .utf8) {
            return data
        }
        guard let start = trimmed.firstIndex(of: "{"),
              let end = trimmed.lastIndex(of: "}"),
              start <= end,
              let data = String(trimmed[start...end]).data(using: .utf8)
        else {
            throw GeminiUsageError.parseFailed("no JSON object found in `agy usage` output")
        }
        return data
    }

    private static func mapSubprocessError(_ error: SubprocessRunnerError) -> GeminiUsageError {
        switch error {
        case .binaryNotFound:
            return .cliNotInstalled
        case let .timedOut(label):
            return .commandFailed("`\(label)` timed out. Run `agy` in Terminal to verify your login.")
        case let .nonZeroExit(_, stderr):
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.localizedCaseInsensitiveContains("login")
                || trimmed.localizedCaseInsensitiveContains("auth")
                || trimmed.localizedCaseInsensitiveContains("sign in")
            {
                return .commandFailed("Not signed in to Antigravity. Run `agy` in Terminal to sign in.")
            }
            return .commandFailed(trimmed.isEmpty ? "Run `agy` in Terminal to sign in." : trimmed)
        case let .launchFailed(details):
            return .commandFailed("Failed to run `agy`: \(details)")
        }
    }
}

private struct AgyUsageReport: Decodable {
    let status: String?
    let response: String?
    let command: AgyUsageCommand?
}

private struct AgyUsageCommand: Decodable {
    let name: String?
    let data: AgyUsageData?
}

private struct AgyUsageData: Decodable {
    let groups: [AgyUsageGroup]?
}

private struct AgyUsageGroup: Decodable {
    let name: String
    let buckets: [AgyUsageBucket]
}

private struct AgyUsageBucket: Decodable {
    let id: String?
    let name: String?
    let window: String?
    let remainingFraction: Double?
    let resetTime: String?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case window
        case remainingFraction = "remaining_fraction"
        case resetTime = "reset_time"
    }
}
