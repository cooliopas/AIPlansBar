# Repository Guidelines

## Project Structure & Modules
- `Sources/AIPlansBar`: SwiftUI app (MenuBarExtras, UsageStore, SettingsStore, MenuCardView, PreferencesView).
- `Sources/AIPlansBarCore`: provider descriptors, fetchers (Claude + Codex), models, logging, keychain/cache.
- `Sources/AIPlansBarClaudeWatchdog`: tiny helper that kills orphaned `claude` PTY children.
- `Sources/AIPlansBarMacros` + `AIPlansBarMacroSupport`: Swift macros for provider registration.
- `Scripts`: `dev_run.sh` (fast debug bundle), `package_app.sh` (release bundle, ad-hoc or identity signed), `compile_and_run.sh` (full kill+package+relaunch loop).

## Build, Test, Run
- Fast iteration: `./Scripts/dev_run.sh` builds debug, bundles into `AIPlansBar.app`, launches.
- Release bundle: `./Scripts/package_app.sh release` produces a codesigned `AIPlansBar.app`. Override signing with `AIPLANSBAR_SIGNING=identity APP_IDENTITY="Developer ID ..."`.
- Dev loop: `./Scripts/compile_and_run.sh` kills any running instance, packages release, relaunches.
- Plain `swift build` works too (just builds the binary; no .app bundle).
- Tests: none yet — the old `Tests/` suite targeted removed providers and was deleted. New tests should land under a future `Tests/AIPlansBarCoreTests/` target.

## Coding Style
- 4-space indent, 120-char lines, explicit `self` is intentional.
- Modern SwiftUI/Observation: `@Observable` models with `@State` ownership and `@Bindable` in views; avoid `ObservableObject`/`@ObservedObject`/`@StateObject`.
- Favor macOS 14+ APIs (`MenuBarExtra`, `SettingsLink`, `Observation`).
- Keep provider data siloed: never mix Claude and Codex identity/plan fields when rendering.

## Agent Notes
- Usage probing relies on the upstream `claude` and `codex` CLIs being installed and logged in on the user's machine. The app calls them via `ProviderDescriptorRegistry.descriptor(for: .claude).fetch(context:)`.
- Login is intentionally NOT in-app. Preferences shows a button that opens Terminal with `claude login` / `codex login`.
- The `AppDelegate` closes the other MenuBarExtra's popover when the user clicks the second one — this is a manual workaround for SwiftUI not coordinating MenuBarExtras.
- Auto-update via Sparkle was removed during the fork; the dependency is no longer in `Package.swift`.
- Localization: `Sources/AIPlansBar/Resources/{en,es,pt-BR}.lproj/Localizable.strings`. Use `NSLocalizedString` for any new user-facing string.
- Bundle ID is `app.aiplansbar`. Keychain/cache paths use `AIPlansBar` (no more `com.steipete.codexbar`).
- Codex provider descriptor in `AIPlansBarCore` still uses the legacy `CodexUsageDataSource`, `CodexProviderSettings`, etc. type names — these are *Codex-the-product*, not *CodexBar-the-old-app*. Don't confuse them.

_Priority rule: a `CLAUDE.md` at the same directory level overrides `AGENTS.md` on conflicts._
