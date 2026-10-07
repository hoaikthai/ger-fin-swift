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
GerFin/Core       Network (APIClient, LiveAPIClient, StubAPIClient, Endpoints), Storage, Theme, Utils
GerFin/Features   Auth/, Dashboard/ — view + @Observable @MainActor view model per feature
GerFin/Shared     Models (Codable DTOs), Session (SessionStore), Views (reusable components)
GerFin/Resources  Localizable.xcstrings, Assets.xcassets
Config/           Dev/Prod xcconfig + Info plists (API_BASE_URL)
```
The project uses file-system synchronized folders: new files under `GerFin/`, `GerFinTests/`
or `GerFinUITests/` are picked up automatically — never edit `project.pbxproj` to add files.

## Conventions
- Swift API Design Guidelines; one primary type per file, named after the type.
- All user-facing text uses keys in `Localizable.xcstrings`: `common.*`, `auth.*`,
  `dashboard.*`, `errors.*`, `validation.*`. No literal UI strings.
- Every error from `APIClient.send` is an `APIError`; show `error.userMessage`.
- View models are tested against `StubAPIClient`; network code against `StubURLProtocol`.
- TDD: write the failing test first.
- Git: Conventional Commits (`type(scope): subject`, imperative, ≤ 72 chars).

## Commands
```bash
export DEST='platform=iOS Simulator,name=iPhone 17'   # any iOS 26+ simulator
xcodebuild build -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -quiet
xcodebuild test  -project GerFin.xcodeproj -scheme GerFin -destination "$DEST" -only-testing:GerFinTests/<Suite> -quiet
```

## API
- Base URL from `Config/Dev.xcconfig` / `Prod.xcconfig` (`http:/$()/…` — `//` starts an xcconfig comment).
- All endpoints live under `/api/v1`; run `ger_fin_api` locally on port 3000 for live testing.
- Launch argument `-uiTestStubAPI` runs the app against canned data with an in-memory session.
