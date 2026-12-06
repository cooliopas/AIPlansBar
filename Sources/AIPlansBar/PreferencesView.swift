import AIPlansBarCore
import AppKit
import SwiftUI

struct PreferencesView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(UsageStore.self) private var usageStore

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section(L("General")) {
                Toggle(L("Launch at login"), isOn: $settings.launchAtLogin)
                Picker(L("Refresh"), selection: $settings.refreshFrequency) {
                    ForEach(RefreshFrequency.allCases) { freq in
                        Text(freq.displayName).tag(freq)
                    }
                }
                HStack {
                    Text(L("Notify on limit resets"))
                    Spacer()
                    Button(L("Preview ✨")) {
                        CelebrationNotifier.preview()
                    }
                }
            }
            ProviderLoginSection(provider: .claude, loginCommand: "claude login")
            ProviderLoginSection(provider: .codex, loginCommand: "codex login")
            ProviderLoginSection(provider: .gemini, loginCommand: "agy")
        }
        .formStyle(.grouped)
        .padding(24)
        .frame(width: 480, height: 590)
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
                    .lineLimit(2)
                Spacer()
            }

            Text(String(
                format: L("Login is handled by the CLI. Open Terminal and run %@, then click Refresh."),
                self.loginCommand))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button(L("Open Terminal & login")) {
                    self.openTerminalLogin()
                }
                Button(L("Refresh now")) {
                    self.usageStore.refreshNow()
                }
                .disabled(self.usageStore.isRefreshing)
            }
        }
    }

    private var hasSnapshot: Bool { self.usageStore.snapshots[self.provider] != nil }
    private var hasError: Bool { self.usageStore.errors[self.provider] != nil }

    private var statusColor: Color {
        if self.hasSnapshot, self.hasError { .orange }
        else if self.hasSnapshot { .green }
        else if self.hasError { .red }
        else { .secondary }
    }

    private var statusText: String {
        if let error = self.usageStore.errors[self.provider] {
            return error
        }
        if let snapshot = self.usageStore.snapshots[self.provider] {
            return snapshot.identity?.accountEmail ?? L("Signed in")
        }
        return L("Not signed in")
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
            if error == nil { return }
        }
        // Fallback when Automation permission isn't granted: copy command and open Terminal.
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(self.loginCommand, forType: .string)
        if let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            NSWorkspace.shared.openApplication(
                at: terminalURL,
                configuration: NSWorkspace.OpenConfiguration())
        }
    }
}
