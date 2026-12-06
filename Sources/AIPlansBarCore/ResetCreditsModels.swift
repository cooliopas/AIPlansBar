import Foundation

/// Display-safe inventory of banked manual limit-reset credits (e.g. Claude "Reset for free"
/// or Codex "Limit Reset Credits"). Never stores redemption handle IDs.
public struct ResetCreditsSnapshot: Codable, Equatable, Sendable {
    /// Expiration dates of each available manual reset credit (`nil` means no expiry).
    public let expirations: [Date?]
    public let updatedAt: Date

    public init(expirations: [Date?], updatedAt: Date) {
        self.expirations = expirations
        self.updatedAt = updatedAt
    }

    /// Returns non-expired reset expirations at `now`, sorted soonest-first (non-expiring last).
    public func availableExpirations(at now: Date = Date()) -> [Date?] {
        self.expirations
            .filter { expiresAt in expiresAt.map { $0 > now } ?? true }
            .sorted { lhs, rhs in
                switch (lhs, rhs) {
                case let (lhs?, rhs?): lhs < rhs
                case (_?, nil): true
                default: false
                }
            }
    }

    public func availableCount(at now: Date = Date()) -> Int {
        self.availableExpirations(at: now).count
    }
}
