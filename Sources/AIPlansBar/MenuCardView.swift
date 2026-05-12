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

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            self.header
            if let snapshot {
                MetricRow(
                    title: ProviderInfo.sessionLabel(self.provider),
                    window: snapshot.primary)
                MetricRow(
                    title: ProviderInfo.weeklyLabel(self.provider),
                    window: snapshot.secondary ?? snapshot.primary)
            } else if let error {
                Text(error)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(NSLocalizedString("Loading usage…", comment: ""))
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
            Image(ProviderInfo.brandImageName(self.provider))
                .resizable()
                .renderingMode(.template)
                .frame(width: 28, height: 28)
                .foregroundStyle(.primary)
            Text(ProviderInfo.displayName(self.provider))
                .font(.system(size: 22, weight: .semibold))
            Spacer()
            Button(action: self.onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(.plain)
            .disabled(self.isRefreshing)
            .opacity(self.isRefreshing ? 0.4 : 1.0)
            .help(NSLocalizedString("Refresh now", comment: ""))
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if let lastRefresh {
                Text(lastRefresh, format: .relative(presentation: .named))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SettingsLink {
                Text(NSLocalizedString("Settings…", comment: ""))
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
            Button(NSLocalizedString("Quit", comment: "")) {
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
        let remaining = max(0, 100 - used)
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
