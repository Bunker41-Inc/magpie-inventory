# Magpie iOS (Hotwire Native shell)

Thin native shell around the Rails app. Contract: `../../docs/NATIVE.md`. No inventory business logic lives in Swift.

## Prerequisites
- Xcode 26+ (built and tested with Xcode 27), iOS 17+ deployment target, Swift 6 language mode
- XcodeGen: `brew install xcodegen`
- Swift Package Manager resolves HotwireNative 1.3.1 automatically

## Generate, build, run
```
cd native/ios
xcodegen generate            # regenerates Magpie.xcodeproj from project.yml
xcodebuild -scheme Magpie -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```
Run from Xcode (open `Magpie.xcodeproj`, scheme Magpie) or install the built app with `xcrun simctl install booted <Magpie.app>` and `xcrun simctl launch booted com.simpleworks.beans`.
Start the Rails server first (`bin/dev`, port 3000). The Debug build talks to `http://localhost:3000`.

## Tests
```
xcodebuild -scheme Magpie -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```
Covers the offline queue (ordering/persistence, result handling, 401, clear, batching, backoff) with a mocked `URLProtocol`, symbology mapping, scan debounce, deep-link routing and the scan hand-off script. The app skips Hotwire/network setup when hosted by XCTest.

## Configuration
- Base URL: build setting `MAGPIE_BASE_URL` in `project.yml` (surfaced as Info.plist `MagpieBaseURL`). Debug `http://localhost:3000`, Release `https://magpieinventory.com`. Change it there and re-run `xcodegen generate`.
- ATS: the localhost exception is compiled into Info.plist only for Debug (`INFOPLIST_PREPROCESSOR_DEFINITIONS = MAGPIE_DEBUG_ATS=1`). Release has no ATS exceptions.
- Path configuration: loaded from `<base>/configurations/ios_v1.json`, with `Magpie/Resources/path-configuration.json` as bundled fallback (refresh it from the server when rules change).
- User agent: `Magpie iOS/<version>;` is prefixed to Hotwire Native's own tokens (`Hotwire Native iOS; Turbo Native iOS; bridge-components: [...]`).
- Display name `Magpie`, bundle id `com.simpleworks.beans` (background sync task `com.simpleworks.beans.sync`), version 2.0.0 and up: the app ships as version 2 of the App Store listing Magpie 1.x shipped under, so its version and build stay above 1.x's (ADR-055). The Android app is `ca.bunker41.magpie`. Theme `#055c54` (AccentColor asset, with a lighter dark-mode variant, read by `AppConfig.themeColor`). Icon, launch logo and launch colour come from `bin/rails brand:assets`. Change `PRODUCT_BUNDLE_IDENTIFIER`, `BG_TASK_IDENTIFIER` and `SyncCoordinator.backgroundTaskIdentifier` together; the bundle id is permanent once the app is submitted.

## Navigation
Tabs: Home `/go/home`, Items `/go/items`, Scan (native action), Counts `/go/counts`, More `/go/more` (everything that isn't a tab, as on the web's More sheet, starting with Search). The first screen of each tab has a search button in its title bar (`MagpieWebViewController`), and every web screen and web view has the pages' background (`AppConfig.canvasColor`) so pushes don't flash white.

On iPad (iOS 18 and later) the tabs are a sidebar when the window is at least 1,000 points wide, and the floating tab bar at the top when it's narrower (`IPadSidebar`, ADR-061).

Signing in or out restarts every tab on Home (`SessionChange`): tabs load lazily, so one opened while signed out would otherwise stay on the sign-in page.

Scan tab (ADR-081): selection is intercepted (`ScanTabInterceptor`). It pulls the trigger of the scanner head on screen (`window.MagpieScanHeadPull()`: the one-at-a-time counter's, the Scan page's, or the one built into a stock screen or the receiving screen, ADR-082); with none on screen it routes to the web Scan page with its camera opening (`ScanPage.url`: `/o/<org>/scan?open=1` for the organization on screen, so the device's copy opens offline, else `/go/scan?open=1`). The path configuration pushes `?open=1` onto the current tab, so the Scan tab stays in view and pulls the page's trigger, as the side buttons do (`scan-head` component). The page looks codes up and shows what they are; no lookup logic lives in Swift. Builds before 33 presented the full-screen scanner here and handed the code to `/go/scan` as `scanner:external`; the web page still takes that from them.

## Deep links
- Custom scheme (development): `magpie://s/<code>`, `magpie://o/<org>/...` map onto the configured base URL. Try: `xcrun simctl openurl booted magpie://s/ABC123`.
- Universal Links: set the host in `Magpie/Magpie.entitlements` (`applinks:magpieinventory.com`), enable the Associated Domains capability for your App ID, and serve `https://<host>/.well-known/apple-app-site-association` (Rails side) with:
  `{"applinks":{"details":[{"appIDs":["<TEAMID>.<bundle id>"],"components":[{"/":"/s/*"},{"/":"/o/*"}]}]}}`
  Only `/s/*` and `/o/*` on the configured base host are routed; everything else is ignored.

## Signing
No secrets are committed. `DEVELOPMENT_TEAM` in `project.yml` is Bunker41's team (`4ZTMY9Z42V`), which publishes Magpie, so Xcode and `xcodebuild` sign with it without any setting. For your own signing, change it there along with the bundle id and App Group, or pass `DEVELOPMENT_TEAM=XXXXXXXXXX` to `xcodebuild`.

## Widgets and the App Group
Home Screen and Lock Screen widgets (ADR-059) live in the `MagpieWidgets` extension. They only read a snapshot the app writes into an App Group container (`Shared/WidgetSnapshot.swift`, written by `App/WidgetSnapshotWriter.swift` from `GET /api/v1/summary` and the offline queue). The group is `APP_GROUP_IDENTIFIER` in `project.yml` (Magpie's is `group.com.simpleworks.beans`); for your own signing, use a group of your own and turn on App Groups for both App IDs (the app's and `<bundle id>.widgets`), or let Xcode's automatic signing do it. Without the group the app still runs; the widgets show "Open Magpie and sign in".

## Bluetooth label printing
The `label-printer` bridge component (ADR-063, docs/NATIVE.md) prints labels on a Phomemo M110/M120/M220: the page
builds the bytes, `Printing/BluetoothLabelPrinter.swift` finds the printer (CoreBluetooth, service `FF00`, write
characteristic `FF02`), remembers it and delivers them with the pauses asked for. Info.plist has
`NSBluetoothAlwaysUsageDescription`. The same component shows label PDFs in QuickLook instead of the web view.

To try it on a phone against a Mac on the local network, build Debug with `MAGPIE_BASE_URL=http://<mac ip>:<port>` and
`MAGPIE_DEV_HOST=<mac ip>`: the dev host joins the app-bound domains, or iOS turns off the page scripts Hotwire Native
needs and it spins forever.

## Push notes
Not implemented. When added: enable Push Notifications capability, register in `AppDelegate`, send the APNs token to the server with the device token flow, and add a "needs attention" notification for conflict/rejected replay results (currently an in-app banner only; no notification permission is requested).

## Offline counting (service worker)
Counts are kept for offline use by the web app's service worker (ADR-047), which iOS runs in an app's web view only on its app-bound domains: `WKAppBoundDomains` in `Info.plist` (magpieinventory.com, www.magpieinventory.com, localhost). `AppDelegate` sets `limitsNavigationsToAppBoundDomains` when the base URL's host is listed, so a Debug build on `http://localhost:3000` and a Release build get offline counting; one pointed at a Mac's LAN address loads normally without it (and `http://` on an IP isn't a secure context anyway). Add a new server host to the list before pointing a build at it.

## Offline queue summary
Token + device id in Keychain (`AfterFirstUnlockThisDeviceOnly`); queue JSON in Application Support with `completeUntilFirstUserAuthentication`. Replay on connectivity regain (NWPathMonitor), app active, after enqueue/configure, with exponential backoff (5 s, doubling, max 5 min), and in a `BGAppRefreshTask`. Applied/conflict/rejected are removed (conflict/rejected logged); network/5xx keep; 401 keeps the queue, sets sign-in-required and `status` reports `configured:false` so the web view fetches a new token. Only `clear` drops operations without a server outcome. A queue file that cannot be decoded is moved aside to `offline-queue.json.corrupt`, never overwritten.

## Release checklist
- For your own copy: replace bundle id, team, display name, base URL, associated domain, BG task id
- Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml` for each upload
- App icon (`Assets.xcassets/AppIcon`, 1024 px, no alpha) and launch screen come from the brand artwork: rerun `bin/rails brand:assets` if it changes
- Host `apple-app-site-association`; verify Universal Links on device
- Confirm Release Info.plist has no ATS exceptions and the Release base URL is HTTPS
- Privacy manifest `Magpie/Resources/PrivacyInfo.xcprivacy`: declares the one required-reason API (`systemUptime`, scan debounce) and the data the Service keeps. Keep it, the App Privacy answers in App Store Connect and the Privacy Policy in step; review `NSCameraUsageDescription`
- `ITSAppUsesNonExemptEncryption` is `false` (HTTPS only), so uploads skip the export compliance question
- Archive with the Release configuration; test on a physical device (camera, background refresh, offline replay)
- TestFlight, then App Store review notes with the demo account: `demo@example.com` / `demo123` (ADR-046). Say it's shared, starts over nightly and can't be deleted; reviewers can sign up to try deleting an account

## Verification status
Verified (run in this repo): `xcodegen generate`; `xcodebuild ... build` succeeds; `xcodebuild ... test` runs 70 tests, 0 failures (2026-12-14); the Debug app installs and launches in the simulator against `http://localhost:3000`, loads `/go/home` (redirected to the web sign-in page) with the five-tab bar. Release builds are archived and uploaded to App Store Connect with `xcodebuild -exportArchive`; 2.1.2 (build 36) has been live on the App Store since 2026-12-14, and the app runs on an iPhone. A generic Bluetooth hand scanner has been tried in it (docs/HAND_SCANNERS.md).

Not written down as verified: camera scanning on a device (VisionKit and AVFoundation paths, torch, denied/Open Settings UI); BGAppRefreshTask execution; NWPathMonitor-triggered replay against the real server; Universal Links; Phomemo printing with a real printer; push (not built).
