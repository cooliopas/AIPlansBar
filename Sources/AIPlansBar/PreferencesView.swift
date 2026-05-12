import AIPlansBarCore
import AppKit
import SwiftUI

struct PreferencesView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(UsageStore.self) private var usageStore

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section(NSLocalizedString("General", comment: "")) {
                Toggle(NSLocalizedString("Launch at login", comment: ""), isOn: $settings.launchAtLogin)
                Picker(NSLocalizedString("Refresh", comment: ""), selection: $settings.refreshFrequency) {
                    ForEach(RefreshFrequency.allCases) { freq in
                        Text(freq.displayName).tag(freq)
                    }
                }
            }
            ProviderLoginSection(provider: .claude, loginCommand: "claude login")
            ProviderLoginSection(provider: .codex, loginCommand: "codex login")
        }
        .formStyle(.grouped)
        .padding(24)
        .frame(width: 480, height: 460)
    }
}

private struct ProviderLoginSection: View {
    @Environment(UsageStore.self) private var usageStore
    let provider: UsageProvider
    let loginCommand: String

    var body: some View {
        Section(ProviderInfo.displayName(self.provider)) {
            HStack(spacing: 8) {
                Circle()
                    .fill(self.statusColor)
                    .frame(width: 10, height: 10)
                Text(self.statusText)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Text(String(
                format: NSLocalizedString(
                    "Login is handled by the CLI. Open Terminal and run %@, then click Refresh.",
                    comment: ""),
                self.loginCommand))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button(NSLocalizedString("Open Terminal & login", comment: "")) {
                    self.openTerminalLogin()
                }
                Button(NSLocalizedString("Refresh now", comment: "")) {
                    Task { await self.usageStore.refresh() }
                }
                .disabled(self.usageStore.isRefreshing)
            }
        }
    }

    private var hasSnapshot: Bool { self.usageStore.snapshots[self.provider] != nil }
    private var hasError: Bool { self.usageStore.errors[self.provider] != nil }

    private var statusColor: Color {
        if self.hasSnapshot { .green }
        else if self.hasError { .red }
        else { .secondary }
    }

    private var statusText: String {
        if let snapshot = self.usageStore.snapshots[self.provider] {
            let email = snapshot.identity?.accountEmail ?? NSLocalizedString("Signed in", comment: "")
            return email
        }
        if let error = self.usageStore.errors[self.provider] {
            return error
        }
        return NSLocalizedString("Not signed in", comment: "")
    }

    private func openTerminalLogin() {
        let script = """
        tell application "Terminal"
            activate
            do script "\(self.loginCommand)"
        end tell
        """
        var error: NSDictionary?
        if let scriptObject = NSAppleScript(source: script) {
            scriptObject.executeAndReturnError(&error)
        }
    }
}
