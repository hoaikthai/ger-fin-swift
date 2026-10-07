# GerFin (Swift)

Native iOS client for GerFin personal finance — SwiftUI port of `ger_fin_app`.

## Requirements
- Xcode 26.2+ with an iOS 26 simulator (or a device on iOS 26+)
- `ger_fin_api` running locally (`http://localhost:3000/api/v1`) for live data

## Run
1. `open GerFin.xcodeproj`
2. Select the **GerFin** scheme and a simulator, then Run.
   - To run on a device, set your team under *Signing & Capabilities*.
   - On a physical device in Debug, `localhost` is the phone itself — set `API_BASE_URL` in `Config/Dev.xcconfig` to the Mac's LAN/`.local` address.
   - To use canned data without the API, add `-uiTestStubAPI` under *Scheme → Run → Arguments*.

## Configure
- Debug → `Config/Dev.xcconfig`, Release → `Config/Prod.xcconfig`.
- Set the production host in `Prod.xcconfig` (`API_BASE_URL = https:/$()/<host>/api/v1`).

## Test
```bash
xcodebuild test -project GerFin.xcodeproj -scheme GerFin -destination 'platform=iOS Simulator,name=iPhone 17'
```
