# AIPlansBar

Minimal macOS menubar app that shows your **weekly remaining %** for Claude and Codex side by side. Click either icon to see Session + Weekly usage in a larger card.

Fork/rewrite of [steipete/CodexBar](https://github.com/steipete/CodexBar) trimmed down to just two providers and the essentials.

## Features

- Two `MenuBarExtra` items: brand icon + weekly %, one per provider (Claude, Codex).
- Click → popover with Session and Weekly usage, progress bars, reset times.
- Auto-refresh on a configurable interval (1m / 5m / 15m / 30m).
- Manual refresh button + last-updated timestamp.
- Login is handled by the upstream CLIs (`claude login`, `codex login`). The app shows status and opens Terminal for you.
- Launch at login toggle.
- Localized in English, Spanish, Brazilian Portuguese.

## Requirements

- macOS 14+
- [`claude` CLI](https://code.claude.com/docs/en/overview) signed in (run `claude login`)
- [`codex` CLI](https://github.com/openai/codex) signed in (run `codex login`)

## Build & Run

Dev iteration (debug build, ad-hoc bundle):
```sh
./Scripts/dev_run.sh
```

Release build (ad-hoc signed bundle):
```sh
./Scripts/package_app.sh release
open AIPlansBar.app
```

Full dev loop (kill running, package release, relaunch):
```sh
./Scripts/compile_and_run.sh
```

## Project layout

```
Sources/
  AIPlansBar/                  SwiftUI app, MenuBarExtras, Preferences, UsageStore.
  AIPlansBarCore/              Provider descriptors, fetchers (Claude + Codex), models.
  AIPlansBarClaudeWatchdog/    Tiny helper that kills orphaned `claude` PTY children.
  AIPlansBarMacros/            Swift macros for provider registration.
  AIPlansBarMacroSupport/      Macro declarations consumed by Core.
```

## License

MIT — see `LICENSE`. Original CodexBar © Peter Steinberger; this fork retains the license terms.
