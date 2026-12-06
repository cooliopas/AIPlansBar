import Foundation
#if canImport(os)
import os
#endif

public enum AIPlansBarLog {
    public enum Level: String, CaseIterable, Identifiable, Sendable {
        case trace
        case verbose
        case debug
        case info
        case warning
        case error
        case critical

        public var id: String { self.rawValue }

        var rank: Int {
            switch self {
            case .trace: 0
            case .verbose: 1
            case .debug: 2
            case .info: 3
            case .warning: 4
            case .error: 5
            case .critical: 6
            }
        }
    }

    private static let subsystem = "app.aiplansbar"
    #if os(macOS)
    private static let levelLock = OSAllocatedUnfairLock<Level>(initialState: .info)
    #endif

    public static func logger(_ category: String) -> AIPlansBarLogger {
        #if canImport(os)
        let osLogger = Logger(subsystem: self.subsystem, category: category)
        return AIPlansBarLogger(osLogger: osLogger)
        #else
        return AIPlansBarLogger()
        #endif
    }

    public static func setLogLevel(_ level: Level) {
        #if os(macOS)
        self.levelLock.withLock { $0 = level }
        #endif
    }

    public static func currentLogLevel() -> Level {
        #if os(macOS)
        self.levelLock.withLock { $0 }
        #else
        .info
        #endif
    }

    fileprivate static func shouldLog(_ level: Level) -> Bool {
        level.rank >= self.currentLogLevel().rank
    }
}

public struct AIPlansBarLogger: Sendable {
    #if canImport(os)
    private let osLogger: Logger

    fileprivate init(osLogger: Logger) {
        self.osLogger = osLogger
    }
    #else
    fileprivate init() {}
    #endif

    public func trace(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.trace, message, metadata: metadata)
    }

    public func verbose(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.verbose, message, metadata: metadata)
    }

    public func debug(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.debug, message, metadata: metadata)
    }

    public func info(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.info, message, metadata: metadata)
    }

    public func warning(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.warning, message, metadata: metadata)
    }

    public func error(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.error, message, metadata: metadata)
    }

    public func critical(_ message: @autoclosure () -> String, metadata: [String: String]? = nil) {
        self.emit(.critical, message, metadata: metadata)
    }

    private func emit(_ level: AIPlansBarLog.Level, _ message: () -> String, metadata: [String: String]?) {
        guard AIPlansBarLog.shouldLog(level) else { return }
        let safeMessage = LogRedactor.redact(message())
        let formatted: String
        if let metadata, !metadata.isEmpty {
            let pairs = metadata
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\(LogRedactor.redact($0.value))" }
                .joined(separator: " ")
            formatted = "\(safeMessage) [\(pairs)]"
        } else {
            formatted = safeMessage
        }
        #if canImport(os)
        switch level {
        case .trace, .verbose, .debug:
            self.osLogger.debug("\(formatted, privacy: .public)")
        case .info:
            self.osLogger.info("\(formatted, privacy: .public)")
        case .warning:
            self.osLogger.warning("\(formatted, privacy: .public)")
        case .error:
            self.osLogger.error("\(formatted, privacy: .public)")
        case .critical:
            self.osLogger.critical("\(formatted, privacy: .public)")
        }
        #endif
    }
}
