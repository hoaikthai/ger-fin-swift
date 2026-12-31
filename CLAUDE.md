# GerFin Swift App — Claude Development Guide

Native SwiftUI rebuild of `../ger_fin_app` (Flutter), backed by the Go API in `../ger_fin_api`.
Design: `docs/superpowers/specs/2026-10-06-ger-fin-app-swift-design.md`.

## Stack
- iOS 26.0+, iPhone only, Swift 6 language mode, Xcode 26.2+
- SwiftUI + Observation; no third-party dependencies
- Swift Testing (unit), XCTest (UI)

## Structure
```
GerFin/App        entry point, RootView (auth gate), AppEnvironment (composition root)
GerFin/Core       Network (APIClient, LiveAPIClient, StubAPIClient, Endpoints), Storage (token stores),
                  Auth (AuthSession, TokenPair), Persistence (LocalStore, EntityRecord, PendingChange, SyncState),
                  Sync (ChangeWriter, SyncEngine, SyncStatus, NetworkMonitor, wire DTOs), Theme, Utils
GerFin/Features   Auth/, Dashboard/, Debts/ — view + @Observable @MainActor view model per feature;
                  Shortcuts/ (App Intents, parsers, Shortcut save service), Rules/ (category rules screen)
GerFin/Shared     Models (Codable DTOs), Repositories (LocalReader, TransactionRepository),
                  Session (SessionStore, SessionCoordinator), Views (reusable components)
GerFin/Resources  Localizable.xcstrings, Assets.xcassets
Config/           Dev/Prod xcconfig + Info plists (API_BASE_URL)
```
The project uses file-system synchronized folders: new files under `GerFin/`, `GerFinTests/`
or `GerFinUITests/` are picked up automatically — never edit `project.pbxproj` to add files.

## Conventions
- Swift API Design Guidelines; one primary type per file, named after the type.
- All user-facing text uses keys in `Localizable.xcstrings`: `common.*`, `auth.*`,
  `dashboard.*`, `errors.*`, `validation.*`, `sync.*`. No literal UI strings.
- Every error from `APIClient.send` is an `APIError`; show `error.userMessage`.
- Every money amount input uses the app's number pad: `AmountDisplay` plus `NumberPad` in a
  bottom `safeAreaInset`, with the model applying keys through `AmountInput.applying`
  (see `TransactionSheet`, `DebtFormView`). Never use a text field or the system keypad for amounts.
- View models are tested against `StubAPIClient`; network code against `StubURLProtocol`.
- TDD: write the failing test first.
- Git: Conventional Commits (`type(scope): subject`, imperative, ≤ 72 chars).

## Offline-first data
- Screens read through `LocalReader`; they never call the API (auth is the only exception).
- Every edit goes through `ChangeWriter` (or a repository built on it): one save updates the
  `EntityRecord` and queues a `PendingChange`. Never insert or edit records directly elsewhere.
- `SyncEngine` (main actor, same context) pushes queued changes, then pulls `GET /sync/changes`.
  A change is marked sent (`attempts += 1`) before its request; merges only target unsent changes.
- People and debt entries sync like other records: an entry and its linked transaction are written together
  through `DebtRepository`/`TransactionRepository`; the API cascades a transaction delete to its entry.
- Category rules and the rule fallback settings sync like other records.
- Ids created on the device must be lowercase UUIDs (`TransactionRepository.newId()`).
- Dashboard totals are computed locally (`DashboardFigures`, `SpendingInsights`) with the API's
  formulas: transfer legs excluded, USD-based conversion, only active accounts in net worth.
- A 401 never logs out: `AuthSession` refreshes once; a rejected refresh sets `needsSignIn` and keeps data.
- Design: `docs/superpowers/specs/2026-10-07-offline-first-sync-design.md`.

## Commands
```bash
export DEST='platform=iOS Simulator,name=iPhone 17'   # any iOS 26+ simulator
xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/<Suite> -quiet
xcrun swift-format lint --strict -r GerFin GerFinTests GerFinUITests   # must print nothing (config: .swift-format)
xcrun swift-format format -i -r GerFin GerFinTests GerFinUITests       # fix formatting in place
```
CI (`.github/workflows/ci.yml`, macOS runner) runs the lint, build and unit tests on every pull request and every push to `main`;
UI tests run in a separate job that may fail without blocking.

## API
- Base URL from `Config/Dev.xcconfig` / `Prod.xcconfig` (`http:/$()/…` — `//` starts an xcconfig comment).
- All endpoints live under `/api/v1`; run `ger_fin_api` locally on port 3000 for live testing.
- UI-test launch arguments: `-uiTestStubAPI` (stub API, in-memory store), `-uiTestSignedIn` (seeded demo
  session), `-uiTestOffline` (no connectivity), `-uiTestLargeData` (with the two above: a generated
  heavy-user set, `LargeDemoData`, for `ScreenTimingTests` and `LargeDataPerformanceTests`).
