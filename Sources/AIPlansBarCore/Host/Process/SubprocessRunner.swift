#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif
import Foundation

public enum SubprocessRunnerError: LocalizedError, Sendable {
    case binaryNotFound(String)
    case launchFailed(String)
    case timedOut(String)
    case nonZeroExit(code: Int32, stderr: String)

    public var errorDescription: String? {
        switch self {
        case let .binaryNotFound(binary):
            return "Missing CLI '\(binary)'. Install it and restart AIPlansBar."
        case let .launchFailed(details):
            return "Failed to launch process: \(details)"
        case let .timedOut(label):
            return "Command timed out: \(label)"
        case let .nonZeroExit(code, stderr):
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "Command failed with exit code \(code)."
            }
            return "Command failed (\(code)): \(trimmed)"
        }
    }
}

public struct SubprocessResult: Sendable {
    public let stdout: String
    public let stderr: String
}

public enum SubprocessRunner {
    private static let log = AIPlansBarLog.logger(LogCategories.subprocess)

    /// Thread-safe flag for communicating between concurrent tasks (e.g. timeout → caller).
    private final class KillFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false

        func set() {
            self.lock.withLock { self.value = true }
        }

        var isSet: Bool {
            self.lock.withLock { self.value }
        }
    }

    private final class ProcessTermination: @unchecked Sendable {
        private let lock = NSLock()
        private var status: Int32?
        private var continuation: CheckedContinuation<Int32, Never>?

        func resolve(_ status: Int32) {
            let continuation: CheckedContinuation<Int32, Never>?
            self.lock.lock()
            self.status = status
            continuation = self.continuation
            self.continuation = nil
            self.lock.unlock()
            continuation?.resume(returning: status)
        }

        func wait() async -> Int32 {
            await withCheckedContinuation { continuation in
                let status: Int32?
                self.lock.lock()
                status = self.status
                if status == nil {
                    self.continuation = continuation
                }
                self.lock.unlock()

                if let status {
                    continuation.resume(returning: status)
                }
            }
        }
    }

    // MARK: - Helpers to move blocking calls off the cooperative thread pool

    /// Reads pipe data on a GCD thread so it does not block the Swift cooperative pool.
    private static func readDataOffPool(_ fileHandle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                var output = Data()
                while true {
                    do {
                        guard let data = try fileHandle.read(upToCount: 64 * 1024), data.isEmpty == false else {
                            break
                        }
                        output.append(data)
                    } catch {
                        break
                    }
                }
                continuation.resume(returning: output)
            }
        }
    }

    /// Terminates a process and its process group off the cooperative pool, escalating from SIGTERM to SIGKILL.
    /// Returns `true` if the process was actually signalled, `false` if it had already exited.
    @discardableResult
    private static func terminateProcessOffPool(_ process: Process, processGroup: pid_t?) -> Bool {
        guard process.isRunning else { return false }
        let pid = process.processIdentifier
        process.terminate()
        if let pgid = processGroup {
            kill(-pgid, SIGTERM)
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4) {
            guard process.isRunning else { return }
            if let pgid = processGroup {
                kill(-pgid, SIGKILL)
            }
            kill(pid, SIGKILL)
        }
        return true
    }

    // MARK: - Public API

    public static func run(
        binary: String,
        arguments: [String],
        environment: [String: String],
        timeout: TimeInterval,
        label: String) async throws -> SubprocessResult
    {
        guard FileManager.default.isExecutableFile(atPath: binary) else {
            throw SubprocessRunnerError.binaryNotFound(binary)
        }

        let start = Date()
        let binaryName = URL(fileURLWithPath: binary).lastPathComponent
        self.log.debug(
            "Subprocess start",
            metadata: ["label": label, "binary": binaryName, "timeout": "\(timeout)"])

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        let termination = ProcessTermination()
        process.terminationHandler = { process in
            termination.resolve(process.terminationStatus)
        }

        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            stdoutPipe.fileHandleForReading.closeFile()
            stdoutPipe.fileHandleForWriting.closeFile()
            stderrPipe.fileHandleForReading.closeFile()
            stderrPipe.fileHandleForWriting.closeFile()
            throw SubprocessRunnerError.launchFailed(error.localizedDescription)
        }

        let pid = process.processIdentifier
        let processGroup: pid_t? = setpgid(pid, pid) == 0 ? pid : nil

        let stdoutTask = Task<Data, Never> {
            await self.readDataOffPool(stdoutPipe.fileHandleForReading)
        }
        let stderrTask = Task<Data, Never> {
            await self.readDataOffPool(stderrPipe.fileHandleForReading)
        }

        let killedByTimeout = KillFlag()

        do {
            let exitCode = try await withTaskCancellationHandler {
                try await withThrowingTaskGroup(of: Int32.self) { group in
                    group.addTask {
                        await termination.wait()
                    }
                    group.addTask {
                        try await Task.sleep(for: .seconds(timeout))
                        // Signal the process BEFORE throwing so `termination.wait()` resolves promptly.
                        guard self.terminateProcessOffPool(process, processGroup: processGroup) else {
                            return await termination.wait()
                        }
                        killedByTimeout.set()
                        throw SubprocessRunnerError.timedOut(label)
                    }
                    let code = try await group.next()!
                    group.cancelAll()
                    return code
                }
            } onCancel: {
                // Immediately kill child on external Task cancellation so `termination.wait()`
                // cannot deadlock structured concurrency unwinding.
                _ = self.terminateProcessOffPool(process, processGroup: processGroup)
            }

            if Task.isCancelled {
                stdoutTask.cancel()
                stderrTask.cancel()
                throw CancellationError()
            }

            if killedByTimeout.isSet {
                let duration = Date().timeIntervalSince(start)
                self.log.warning(
                    "Subprocess timed out (race)",
                    metadata: [
                        "label": label,
                        "binary": binaryName,
                        "duration_ms": "\(Int(duration * 1000))",
                    ])
                stdoutTask.cancel()
                stderrTask.cancel()
                throw SubprocessRunnerError.timedOut(label)
            }

            let stdoutData = await stdoutTask.value
            let stderrData = await stderrTask.value
            let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
            let stderr = String(data: stderrData, encoding: .utf8) ?? ""

            if exitCode != 0 {
                let duration = Date().timeIntervalSince(start)
                self.log.warning(
                    "Subprocess failed",
                    metadata: [
                        "label": label,
                        "binary": binaryName,
                        "status": "\(exitCode)",
                        "duration_ms": "\(Int(duration * 1000))",
                    ])
                throw SubprocessRunnerError.nonZeroExit(code: exitCode, stderr: stderr)
            }

            let duration = Date().timeIntervalSince(start)
            self.log.debug(
                "Subprocess exit",
                metadata: [
                    "label": label,
                    "binary": binaryName,
                    "status": "\(exitCode)",
                    "duration_ms": "\(Int(duration * 1000))",
                ])
            return SubprocessResult(stdout: stdout, stderr: stderr)
        } catch {
            let duration = Date().timeIntervalSince(start)
            self.log.warning(
                "Subprocess error",
                metadata: [
                    "label": label,
                    "binary": binaryName,
                    "duration_ms": "\(Int(duration * 1000))",
                ])
            _ = self.terminateProcessOffPool(process, processGroup: processGroup)
            stdoutTask.cancel()
            stderrTask.cancel()
            throw error
        }
    }
}
