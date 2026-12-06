#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Foundation
#if os(macOS)
import os.lock
#endif

public enum ProviderVersionDetector {
    private struct BinaryFingerprint: Equatable, Sendable {
        let path: String
        let modifiedAt: Date?
        let fileSize: UInt64?
    }

    private struct CachedVersion: Sendable {
        let fingerprint: BinaryFingerprint
        let version: String?
        let cachedAt: Date
    }

    private static let negativeCacheTTL: TimeInterval = 300
    #if os(macOS)
    private static let cache = OSAllocatedUnfairLock<[String: CachedVersion]>(initialState: [:])
    #endif

    public static func claudeVersion() -> String? {
        let env = ProcessInfo.processInfo.environment
        guard let path = BinaryLocator.resolveClaudeBinary(env: env) else { return nil }
        return self.cachedVersion(key: "claude", path: path) {
            Self.run(path: path, args: ["--version"], environment: Self.childEnvironment(from: env), timeout: 3.0)
        }
    }

    public static func claudeVersionAsync() async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Self.claudeVersion())
            }
        }
    }

    public static func codexVersion() -> String? {
        let env = ProcessInfo.processInfo.environment
        guard let path = BinaryLocator.resolveCodexBinary(env: env) else { return nil }
        return self.cachedVersion(key: "codex", path: path) {
            let childEnv = Self.childEnvironment(from: env)
            for args in [["--version"], ["version"], ["-v"]] {
                if let version = Self.run(path: path, args: args, environment: childEnv) { return version }
            }
            return nil
        }
    }

    public static func antigravityVersion() -> String? {
        let env = ProcessInfo.processInfo.environment
        guard let path = BinaryLocator.resolveAntigravityBinary(env: env) else { return nil }
        return self.cachedVersion(key: "agy", path: path) {
            var childEnv = Self.childEnvironment(from: env)
            childEnv["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
            return Self.run(path: path, args: ["--version"], environment: childEnv, timeout: 3.0)
        }
    }

    public static func geminiVersion() -> String? {
        self.antigravityVersion()
    }

    private static func childEnvironment(from env: [String: String]) -> [String: String] {
        var childEnv = env
        childEnv["PATH"] = PathBuilder.effectivePATH(purposes: [.rpc, .nodeTooling], env: env)
        return childEnv
    }

    private static func cachedVersion(
        key: String,
        path: String,
        detect: () -> String?) -> String?
    {
        let resolvedPath = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let fingerprint = self.fingerprint(for: resolvedPath)
        let now = Date()
        #if os(macOS)
        if let cached = self.cache.withLock({ $0[key] }), cached.fingerprint == fingerprint {
            if cached.version != nil || now.timeIntervalSince(cached.cachedAt) < self.negativeCacheTTL {
                return cached.version
            }
        }
        #endif

        let version = detect()
        #if os(macOS)
        self.cache.withLock {
            $0[key] = CachedVersion(fingerprint: fingerprint, version: version, cachedAt: now)
        }
        #endif
        return version
    }

    private static func fingerprint(for path: String) -> BinaryFingerprint {
        let attrs = try? FileManager.default.attributesOfItem(atPath: path)
        let modifiedAt = attrs?[.modificationDate] as? Date
        let size = (attrs?[.size] as? NSNumber)?.uint64Value
        return BinaryFingerprint(path: path, modifiedAt: modifiedAt, fileSize: size)
    }

    static func run(
        path: String,
        args: [String],
        environment: [String: String]? = nil,
        timeout: TimeInterval = 2.0) -> String?
    {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        if let environment {
            proc.environment = environment
        }
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice

        let exitSemaphore = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try proc.run()
        } catch {
            return nil
        }

        let didExit = exitSemaphore.wait(timeout: .now() + timeout) == .success
        if !didExit, !Self.forceExit(proc, exitSemaphore: exitSemaphore) {
            return nil
        }

        let data = out.fileHandleForReading.readDataToEndOfFile()
        guard proc.terminationStatus == 0,
              let text = String(data: data, encoding: .utf8)?
                  .split(whereSeparator: \.isNewline).first
        else { return nil }
        let trimmed = TextParsing.stripANSICodes(String(text)).trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func forceExit(_ proc: Process, exitSemaphore: DispatchSemaphore) -> Bool {
        guard proc.isRunning else { return true }

        proc.terminate()
        if exitSemaphore.wait(timeout: .now() + 0.5) == .success {
            return true
        }

        guard proc.isRunning else { return true }
        kill(proc.processIdentifier, SIGKILL)
        return exitSemaphore.wait(timeout: .now() + 1.0) == .success
    }
}
