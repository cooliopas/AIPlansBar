import AIPlansBarCore
import AppKit
import SwiftUI

struct MenuCardView: View {
    let provider: UsageProvider
    let snapshot: UsageSnapshot?
    let error: String?
    let isRefreshing: Bool
    let lastRefresh: Date?
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            self.header
            if let snapshot {
                if let primary = snapshot.primary {
                    MetricRow(
                        title: ProviderInfo.sessionLabel(self.provider),
                        window: primary)
                }
                if let secondary = snapshot.secondary {
                    MetricRow(
                        title: ProviderInfo.weeklyLabel(self.provider),
                        window: secondary)
                }
                if snapshot.primary == nil, snapshot.secondary == nil {
                    MetricRow(
                        title: ProviderInfo.weeklyLabel(self.provider),
                        window: nil)
                }
                if let expirations = snapshot.resetCredits?.availableExpirations(), !expirations.isEmpty {
                    BankedResetsRow(expirations: expirations)
                }
                if let error {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else if let error {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(L("Loading usage…"))
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Divider()
            self.footer
        }
        .padding(24)
        .frame(width: 420)
    }

    private var header: some View {
        HStack(spacing: 12) {
            if let icon = ProviderInfo.brandImage(for: self.provider, size: 28) {
                Image(nsImage: icon)
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: 28, height: 28)
                    .foregroundStyle(.primary)
            }
            Text(ProviderInfo.displayName(self.provider))
                .font(.system(size: 22, weight: .semibold))
            Spacer()
            Button(action: self.onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(self.isRefreshing)
            .opacity(self.isRefreshing ? 0.4 : 1.0)
            .help(L("Refresh now"))
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let timestamp = self.snapshot?.updatedAt ?? self.lastRefresh {
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(timestamp, format: .relative(presentation: .named))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            SettingsLink {
                Text(L("Settings…"))
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture().onEnded {
                self.onOpenSettings()
            })
            Button(L("Quit")) {
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
        }
    }
}

private struct MetricRow: View {
    let title: String
    let window: RateWindow?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(self.title)
                    .font(.system(size: 16, weight: .medium))
                Spacer()
                Text(self.percentText)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            ProgressView(value: self.fraction)
                .progressViewStyle(.linear)
                .tint(self.tint)
            if let resetText = self.window?.resetDescription {
                Text(resetText)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var fraction: Double {
        guard let used = self.window?.usedPercent else { return 0 }
        return max(0, min(1, used / 100))
    }

    private var percentText: String {
        guard let used = self.window?.usedPercent else { return "—" }
        let remaining = min(100, max(0, 100 - used))
        return "\(Int(remaining.rounded()))%"
    }

    private var tint: Color {
        let remaining = 100 - (self.window?.usedPercent ?? 0)
        return switch remaining {
        case ..<10: .red
        case ..<25: .orange
        default: .green
        }
    }
}

private struct BankedResetsRow: View {
    let expirations: [Date?]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(L("Banked resets"))
                    .font(.system(size: 15, weight: .medium))
                Spacer()
                Text("+\(self.expirations.count)")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            ForEach(Array(self.expirations.enumerated()), id: \.offset) { _, expiresAt in
                Text(self.expiryLabel(for: expiresAt))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func expiryLabel(for date: Date?) -> String {
        guard let date else { return L("No expiration") }
        return String(format: L("Expires %@"), UsageFormatter.resetDescription(from: date))
    }
}
