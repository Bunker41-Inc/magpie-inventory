# Native apps (Hotwire Native)

The iOS and Android apps are thin native shells around the Rails app. Rails
renders nearly every screen; native code exists only where the device adds real
value: camera scanning, haptics, durable offline storage, Bluetooth label printing,
widgets and lifecycle. Push isn't built yet.
**No inventory business logic lives in Swift or Kotlin.**

```
native/ios       Swift, Hotwire Native iOS (SPM), XcodeGen project spec
native/android   Kotlin, Hotwire Native Android (Gradle)
```

## 1. Server contract

| Purpose | Endpoint | Notes |
|---|---|---|
| Start URL | `GET /` | Redirects to the last organization's dashboard, or to sign-in |
| Tab entry points | `GET /go/home`, `/go/items`, `/go/counts`, `/go/locations`, `/go/scan`, `/go/activity`, `/go/search`, `/go/more` | Redirect into the last-used organization (`/go/scan?open=1` keeps `?open=1`: the Scan page's camera opens at once) |
| Path configuration | `GET /configurations/ios_v1.json`, `/configurations/android_v1.json` | Hotwire Native rules (modal contexts, pull-to-refresh) |
| Native detection | User-Agent contains `Hotwire Native`; from an Android web view (`; wv)`), also the `native_app=1` cookie the Android app sets at launch, since its service worker's requests carry the plain web view user agent (`NativeAppRecognition`) | Rails hides web chrome (sidebar, tab bar) for native |
| Device token | `POST /o/<org>/native/device_token` (session cookie + CSRF, called by web JS) | Returns `{token, expires_at, organization, api_base, scopes}` |
| Offline replay | `POST /api/v1/sync/mutations` with `Authorization: Bearer <token>` | Body `{ mutations: [{id, type, payload, recorded_at}], sent_at }` → `{ results: [{id, status: applied\|conflict\|rejected, ...}] }` |
| Token check | `GET /api/v1/me` | 401 ⇒ token revoked/expired/membership removed |

Authentication for web screens is the normal Devise session cookie inside the
web view. Native code never sees or stores a password.

## 2. Bridge components (`@hotwired/hotwire-native-bridge` 1.2.x)

The web halves live in `app/javascript/controllers/bridge/`. They are attached to
a hidden element rendered only for native requests inside an organization, except
`swipe-back`, which goes on the control it's for.

### `barcode-scanner`

| Direction | Event | Data |
|---|---|---|
| web → native | `scan` | `{ mode: "lookup"\|"adjust"\|"move"\|"capture"\|"count"\|"receive"\|"waste"\|"deliver"\|"use"\|"checkout"\|"choose", continuous: Bool, title: String }` |
| native → web | reply (repeatable for continuous) | `{ code: String, symbology: String }` |
| native → web | reply | `{ cancelled: true }` when the person closes the scanner |
| native → web | reply | `{ error: "camera_denied" \| "unavailable" }` |

* `continuous: false` → close the scanner after the first code.
* `continuous: true` → keep scanning; reply once per code; ignore the same code
  repeated within 1.5 s; play a success haptic per accepted code.
* `symbology` uses the shared vocabulary: `qr_code, code_128, code_39, code_93,
  ean_13, ean_8, upc_a, upc_e, itf, data_matrix, pdf_417, aztec, codabar`.
* iOS: VisionKit `DataScannerViewController` when `isSupported && isAvailable`,
  otherwise an `AVCaptureSession` + `AVCaptureMetadataOutput` fallback. Torch
  toggle, camera permission prompt (`NSCameraUsageDescription`), denied state
  with a button to open Settings.
* Android: ML Kit Barcode Scanning + CameraX `PreviewView` (continuous),
  torch toggle, runtime `CAMERA` permission with rationale and denied state.
  Since ADR-083 it's the fallback: the pages' scanner heads use the camera in
  the web view (see "Android: the camera in the page" below).
* iPhone builds without `scan-head` still get it from every scanner head, in
  the head's mode: one code for a barcode box (`capture`) and for choosing an
  item, continuous on a count (the counter's head and the list's) and when
  receiving.

### Other scanners: adapters (ADR-091)

A manufacturer's scanner (Zebra DataWedge intents or SDK, Socket Mobile, Infinite Peripherals, Honeywell, …) would be
an adapter, none built yet: native code that reads it and hands each code to the page with
`window.MagpieScanner.receive({ code, symbology, source, deviceId })` (or `scanner:external` with that detail),
from a bridge component's web half or script run in the web view once `body[data-scanner-ready]` is set. The page
routes it as any scan. Proprietary SDKs stay out of the open-source core. Keyboard-mode scanners need no native
code at all. See docs/HAND_SCANNERS.md.

### `scan-head` (iOS)

The counter's scanner head (ADR-070): a camera window inside the one-at-a-time counter, read one code per pull of the
trigger. The Scan page (`/o/<org>/scan`, ADR-081) has the same head on its own, to look codes up: the page shows what
each code is on the tape under the window and stays ready for the next. The screens whose scans fill them in have it
built in (ADR-082): the stock screens' "which item?" step (Update stock, Move stock, Check out, Add what came in, Use
stock, Log waste), where a read chooses the item, and receiving an order, where each read adds a serial number to a
line. Since ADR-083 there's no other camera on the web: a barcode box's scan button opens one under the box, where a
read fills the box in and the head puts itself away (`capture`), and a count's list has one at the top (`count`, as
the counter's). All use this contract unchanged; the page's `scan_head_controller.js` decides what a read means
(`mode` "count", "lookup", "capture", the stock screen's mode, "choose" on one drawn offline, or "receive"). The page draws the shutter and the
SCAN trigger; the app draws the picture, laser, corners, a flash on a read, the torch and a close button, in a view
laid over the page's window. One head is on screen at a time.

| Direction | Event | Data |
|---|---|---|
| web → native | `open` | `{ x, y, width, height, radius }`: the window in page (document) pixels |
| web → native | `move` | the same, when the window moves or changes size (the page checks every 100 ms while open) |
| web → native | `trigger` | `{}`: read one code, or give up after 2.5 s |
| web → native | `close` | `{}` |
| native → web | reply to `open` (repeatable) | `{ event: "ready" }` once the camera runs |
| native → web | reply | `{ event: "pressed" }`: a tap on the window or a side button pulled the trigger (the app is already reading) |
| native → web | reply | `{ event: "read", code, symbology }` (same vocabulary and UPC-A normalising as `barcode-scanner`) |
| native → web | reply | `{ event: "miss" }`: a pull that read nothing |
| native → web | reply | `{ event: "closed" }`: the person tapped its × |
| native → web | reply | `{ event: "error", error: "camera_denied" \| "unavailable" }` |

* The view lives in the web view's scroll view at the window's page position, so it scrolls with the page untold.
* Codes are taken only while the trigger is pulled, and only from the band around the laser (`rectOfInterest`).
* Side buttons: `AVCaptureEventInteraction` (iOS 17.2+; volume, and Camera Control on iPhone 16), which iOS delivers
  only while the app's camera runs and the view is on screen.
* An iPhone build without the component: the page opens the full-screen `barcode-scanner` instead, in the head's
  mode: `count` (continuous) on the counter and a count's list, `lookup` (one code) on the Scan page, `capture` (one
  code) for a barcode box, the screen's mode on the stock screens (one code, which chooses the item as before), and
  `receive` (continuous) when receiving. Its code comes back as `scanner:external` and shows on the head's tape
  (`scanner:handed`), or fills in the box.
* Android: the camera in the page. The Android app has no `scan-head` component, but its web view plays the page's
  camera, so the head runs as in a browser (getUserMedia, the head's own reader, flashlight and **Scan from a
  photo**). `lib/camera_choice.js` decides: user agent `Hotwire Native Android`, no `scan-head` component, and
  `navigator.mediaDevices.getUserMedia` there. `MagpieWebChromeClient.onPermissionRequest` answers the page: only
  `RESOURCE_VIDEO_CAPTURE`, only for the app's own origin (`AppConfig.baseUrl`), granted once the runtime `CAMERA`
  permission is (asked for with the scanner's reason shown first when Android says to, `WebCamera`); anything else is
  left to Hotwire. If getUserMedia still fails, the head opens the full-screen `barcode-scanner` in its mode, and every
  head goes straight there after, until the web view loads the app afresh.
* The Scan page opened with `?open=1` opens the camera at once: in the app, as soon as the `scan-head` bridge
  controller has connected (the page waits up to 2 s for it). The page is kept by the service worker, so it opens
  offline too, and looks codes up on the device's copy of the items and places when the server can't be reached.

### `haptics`

| web → native | `feedback` | `{ style: "success" \| "error" \| "light" }` |

### `label-printer` (iOS)
Prints labels on a Bluetooth label printer (Phomemo M110/M120/M220, ADR-063). The page draws each label
(`lib/label_raster.js`) and builds the printer's commands (`lib/printers/phomemo.js`); the app only finds the printer
(service `FF00`, write characteristic `FF02`), remembers it, and delivers the bytes with the pauses given.

| Direction | Event | Data | Reply |
|---|---|---|---|
| web → native | `print` | `{ model: "m110", label, total, writes: [{ data: base64, delay: ms }] }` | `{ ok: true }` or `{ ok: false, error, cancelled? }` |
| web → native | `forget` | `{}` | |
| web → native | `pdf` | `{ name, data: base64 }`: a PDF for the system's preview (Print, Share), instead of loading it into the web view, which leaves the page behind it stuck | `{ ok }` |

### `print` (iOS, Android)
The system print sheet (Android: print dialog) for the page on screen, since `window.print()` does nothing in the app's
web view. The page's print styles apply, as in a browser (`.no-print` is left out). A Print button
(`shared/_print_button`) starts hidden in the app and `bridge--print` shows it, so an app without the component (iOS
before 2.1.0 build 33) never shows a button that does nothing. A popover on iPad.

| Direction | Event | Data |
|---|---|---|
| web → native | `print` | `{ title }`: the print job's name (else "Magpie") |

### `swipe-back` (iOS, ADR-094)
Since iOS 26 a swipe to the right anywhere on a screen goes back (`interactiveContentPopGestureRecognizer`), and it
took over the counter's thumbwheel, which is dragged sideways. `bridge--swipe-back` sits on each thumbwheel
(`stock_counts/_tally`, `shared/_counter`) rather than on the hidden element: it sends `off` when the first one
connects and `on` when the last one goes. `MagpieWebViewController` keeps that screen's choice and applies it when the
screen has appeared (not before, or coming back to it with a swipe would cancel the swipe), and turns the swipe back
on as the screen goes, for the next screen in the same navigation controller. The swipe from the left edge and the
back button still go back. iOS before 26 and Android have only the edge swipe, which the thumbwheel is clear of.

| Direction | Event | Data |
|---|---|---|
| web → native | `off`, `on` | `{}` |

### `offline-queue`

Durable native copy of pending offline operations, replayed even when the web
view is closed. The operation `id` is the server idempotency key, shared with
the web outbox — duplicates from both paths are harmless.

| Direction | Event | Data / reply |
|---|---|---|
| web → native | `status` | reply `{ configured: Bool, organization: String?, pending: Int }` |
| web → native | `device` | reply `{ device_id, device_name, platform: "ios"\|"android", app_version }` (device_id: stable random UUID stored in Keychain / EncryptedSharedPreferences) |
| web → native | `configure` | `{ token, api_base, organization, expires_at }` → store token in Keychain (iOS, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) / EncryptedSharedPreferences (Android) |
| web → native | `enqueue` | `{ id, type, payload, recorded_at }` → persist to app-private storage with file protection; reply `{ id, status: "stored" }` |
| web → native | `clear` | delete queue, token and organization (sign-out) |

Replay rules (native):
1. When connectivity returns (NWPathMonitor / ConnectivityManager callback), on
   app foreground, and in background work (BGTaskScheduler `BGAppRefreshTask` /
   WorkManager with network constraint), POST pending ops in `recorded_at`
   order, ≤ 100 per request, with `sent_at` = device now.
2. For each result: `applied`, `conflict`, `rejected` → remove from the queue
   (an `applied` adjustment may carry `data.approval_status: "pending"` when the
   organization requires approval — it was accepted and will apply once approved)
   (conflicts and rejections are kept in a small "needs attention" log with the
   server message, shown via a native banner/notification). Network error or
   5xx → keep, exponential backoff.
3. HTTP 401 → keep the queue, mark "sign-in required", stop retrying until the
   web view reconfigures a new token.
4. Never drop an operation without a server outcome, except on explicit `clear`.

## 3. Navigation & UX

* Tabs: Home (`/go/home`), Items (`/go/items`), Scan (native action, ADR-081:
  it pulls the trigger of the scanner head on screen, via
  `window.MagpieScanHeadPull()`, which is the one-at-a-time counter's, the
  Scan page's, the one built into a stock screen or the receiving screen
  (ADR-082), or a count's list's or a barcode box's (ADR-083): an open head
  first, then one in view; with none on screen it routes to the Scan page with
  `?open=1`, so its camera opens straight away: `/o/<org>/scan?open=1` for
  the organization of the page on screen, else `/go/scan?open=1`. The path
  configuration pushes that onto the current tab rather than presenting a
  modal, so the Scan tab stays in view to pull the trigger again, as do the
  side buttons. App builds before 33 present the full-screen `lookup`
  scanner instead and hand its code to `/go/scan` (a modal) as
  `scanner:external` once `[data-scanner-ready]` is set; the page shows it on
  its tape. Android does the same through the bridge),
  Counts (`/go/counts`), More (`/go/more`: everything that isn't a tab, the same
  list as the web's More sheet, starting with Search). On iOS the first screen of
  each tab also has a search button in its title bar.
* The tab bar (the sidebar on iPad) is hidden while signed out and before a
  first organization, where every tab would open the same page. Each tab's
  first screen reports where its `/go/...` address landed, after redirects;
  `SessionChange.showsTabs` shows the bar for `/o/...`, hides it for the
  sign-in pages and `/organizations/new`, and leaves it for anything else (the
  offline page). The answer is kept for the next launch so the bar doesn't
  flash; a new install starts without it.
* On Android the tab bar looks like the web's: white (dark: `#141922`) with a
  hairline on top (`tab_bar_background`), not Material's tinted surface. It runs
  down behind the system's navigation buttons, edge to edge, so they sit on it.
  While it shows, `TabsController` turns off the translucent scrim Android puts
  behind 3-button navigation (`isNavigationBarContrastEnforced`), which would
  otherwise paint a second, whiter band. When the bar is hidden (signed out,
  keyboard up, a modal), the scrim comes back because the page is behind the buttons.
* Modal context for forms per path configuration. `/scan` is a modal (older
  builds' hand-off); `/scan?open=1` is pushed with pull-to-refresh off (rules
  see the query string).
* Titles: the title bar shows the page's `<title>`, which in the native apps is
  the page's short heading without the brand (`document_title`). So pages don't
  repeat it there: `page_header` moves its heading to the title bar (visually
  hidden, still a heading for screen readers, via `.native-sr-only`) and drops
  its back link for the native back button, which shows the previous screen's
  title. Settings pages use `settings_title`; forms use `cancel_link_to` (Done
  closes the modal). Pass `native_title:` when the heading isn't the title
  (Home's greeting stays visible). Web and the installed web app are unchanged.
* Native loading and error screens (offline error with Retry). With a service
  worker in the web view they're rarely reached offline: a tap with no
  connection is answered from the device, with a count's stored copy or the
  offline page that lists the stored counts (ADR-047).
* Service workers: Android's web view runs them over HTTPS. iOS runs them only
  on the app's app-bound domains (`WKAppBoundDomains` in Info.plist:
  magpieinventory.com, www., localhost), so the web views keep to those hosts
  when the base URL is one of them (`AppConfig.limitsToAppBoundDomains`). A
  build pointed at another host (a Mac's LAN address) works but keeps nothing
  for offline use. A new production host goes in that list (ten at most).
* Deep links: `https://<host>/s/<code>` (label QR codes) and `/o/...` paths open
  in the app (Universal Links / App Links config documented, host configurable).
* Base URL from build configuration (`MagpieBaseURL` / `BuildConfig.BASE_URL`):
  Debug `http://localhost:3000` (iOS simulator) / `http://10.0.2.2:3000` (Android
  emulator); Release `https://magpieinventory.com`.
* User agent suffix: `Magpie iOS/<version>` / `Magpie Android/<version>` in
  addition to Hotwire Native's own token.

## 4. Build & test

See `native/ios/README.md` and `native/android/README.md` for exact commands.
The apps build and pass their unit tests: 70 on iOS and 66 on Android (2026-12-14).

Both are in the stores. The iPhone and iPad app is version 2 of the existing App Store
listing (ADR-055), and the Android app has been on Google Play since 2026-12-12. Both
run on phones. On a physical device, only hand scanners have been tried and written
down: one generic Bluetooth scanner, in the iPhone and Android apps and a browser
(docs/HAND_SCANNERS.md). The cameras, sending the offline queue in the background
(BGTaskScheduler, WorkManager), Universal Links and App Links, and Phomemo printing
haven't been written down as tried on a device (docs/TESTING.md §7).
