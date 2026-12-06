# Repository Guidelines

## Project Structure & Modules
- `Sources/AIPlansBar`: AppKit + SwiftUI menubar app (`StatusItemController`, `UsageStore`, `SettingsStore`, `MenuCardView`, `PreferencesView`, `CelebrationOverlay`, `L10n`).
- `Sources/AIPlansBarCore`: zero-dependency provider descriptors and fetchers (Claude, Codex, Gemini via `agy`), models, `os.Logger` logging, ephemeral HTTP, keychain cache.
- `Sources/AIPlansBarClaudeWatchdog`: tiny helper that kills orphaned `claude` PTY children.
- `Tests/AIPlansBarCoreTests`: Swift Testing unit tests for core parsing, cancellation, and ephemeral networking.
- `Scripts`: `dev_run.sh` (fast debug bundle), `package_app.sh` (release bundle, ad-hoc or identity signed), `compile_and_run.sh` (full kill+package+relaunch loop).

## Build, Test, Run
- Fast iteration: `./Scripts/dev_run.sh` builds debug, bundles into `AIPlansBar.app`, launches.
- Release bundle: `./Scripts/package_app.sh release` produces a codesigned `AIPlansBar.app`. Override signing with `AIPLANSBAR_SIGNING=identity APP_IDENTITY="Developer ID ..."`.
- Dev loop: `./Scripts/compile_and_run.sh` kills any running instance, packages release, relaunches.
- Plain `swift build` and `swift test` run directly with zero external SwiftPM dependencies.

## Coding Style
- 4-space indent, 120-char lines, explicit `self` is intentional.
- Modern SwiftUI/Observation: `@Observable` models with `@Bindable` in views; avoid `ObservableObject`/`@ObservedObject`/`@StateObject`.
- Keep provider data siloed: never mix Claude, Codex, and Gemini identity/plan fields when rendering.
- Keep `AIPlansBar` lightweight: use `EphemeralURLSession.shared` (no `URLSession.shared` / SQLite caches), keep popovers mounted only while visible, and never reintroduce browser cookie scraping or WebKit.

## Agent Notes
- Usage probing relies on the official `claude`, `codex`, and `agy` CLIs installed and logged in on the user's machine (`ProviderDescriptorRegistry.descriptor(for:).fetchOutcome(context:)`).
- Gemini strictly uses the official unmodified `agy --log-file /dev/null usage --json` command to stay compliant with Google ToS — never scrape `gemini.google.com`, read browser cookies, or extract OAuth client secrets.
- Login is intentionally NOT in-app. Preferences opens Terminal with `claude login` / `codex login` / `agy`.
- Popovers are managed by `StatusItemController` (`NSStatusItem` + `NSPopover`); `AppDelegate` closes sibling popovers on open and terminates active PTY children on quit.
- Localization: `Sources/AIPlansBar/Resources/{en,es,pt-BR}.lproj/Localizable.strings`. Always use `L("...")` (which loads from `Bundle.module`) for user-facing strings.
- Bundle ID is `app.aiplansbar`. Keychain/cache paths use `AIPlansBar`.
- Codex types in `AIPlansBarCore` (`CodexUsageDataSource`, `CodexProviderSettings`, etc.) refer to *Codex-the-product*, not *CodexBar*.
