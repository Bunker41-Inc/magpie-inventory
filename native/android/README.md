# Magpie for Android (Hotwire Native shell)

Thin Kotlin shell around the Rails app. Rails renders every screen; native code only adds
camera scanning, haptics, a durable offline queue, deep links and app lifecycle. The contract
with the server and the web bridge controllers is **docs/NATIVE.md** (repo root); this README
covers the Android side only. There is no inventory business logic in Kotlin: offline payloads
are stored and replayed byte-for-byte.

| | |
|---|---|
| Display name | `Magpie` (placeholder) |
| applicationId / namespace | `ca.bunker41.magpieinventory` (the Play package; permanent once published) / `com.example.magpie` (Kotlin package, internal only) |
| minSdk / targetSdk / compileSdk | 28 / 36 / 36 |
| Hotwire Native Android | 1.4.1 (`dev.hotwire:core`, `dev.hotwire:navigation-fragments`) |
| Toolchain | Gradle 9.8.2 (wrapper, checksum-pinned), AGP 9.5.1 with built-in Kotlin, KGP/Kotlin 2.4.21, JDK 21 |
| Scanning | CameraX 1.6.2 (`PreviewView`, `LifecycleCameraController`, `camera-mlkit-vision`) + ML Kit Barcode Scanning 17.3.0 (bundled model, works offline) |
| Background work | WorkManager 2.11.2 |
| HTTP (replay) | OkHttp 5.3.2 |
| Theme | Material 3 DayNight, brand color `#055c54` (box teal), dark theme via `values-night` |

Versions were checked against Google Maven / Maven Central on 2026-11-11. Several newer AndroidX
releases (core 1.19, activity 1.13, appcompat 1.8, lifecycle 2.11, work 2.12, material 1.14) and
OkHttp ≥ 5.4 require **compileSdk 37**; they're held back on purpose because this project targets
compileSdk 36. Bump compileSdk first if you want them.

## Layout

```
app/src/main/kotlin/com/example/magpie/
  MagpieApplication.kt      Hotwire config, bridge registration, path configuration, offline wiring
  AppConfig.kt              BuildConfig.BASE_URL, user-agent token, path-config URL
  main/MainActivity.kt      HotwireActivity: tabs, Scan action, deep links, offline banners
  main/TabsController.kt    Bottom navigation (4 Hotwire navigators + native Scan action)
  main/MagpieTab.kt         Tab definitions (/go/home, /go/items, Scan, /go/counts, /go/more)
  main/DeepLinks.kt         App Link / magpie:// resolver (pure, unit-tested)
  web/MagpieWebFragment.kt  Default web destination with native loading + error (Retry) screens, and the
                            CAMERA permission for the pages' scanner heads
  web/MagpieWebChromeClient.kt  Grants the page's camera request (getUserMedia) to Magpie's origin
  web/WebCamera.kt          The decision for a page's camera request (pure, unit-tested)
  web/MagpieWebView.kt      Appends "Magpie Android/<version>" to Hotwire's user agent
  bridge/                   barcode-scanner, haptics, offline-queue bridge components
  scanner/                  ScannerActivity (CameraX + ML Kit), ScanSessions, Symbology, ScanDebouncer
  haptics/Haptics.kt        HapticFeedbackConstants with Vibrator fallback
  offline/                  OfflineQueueStore, ReplayEngine, CredentialStore (pure Kotlin, unit-tested),
                            KeystoreSecretStore, OfflineSync, ReplayScheduler/ReplayWorker,
                            ConnectivityMonitor, AttentionNotifier (Android)
app/src/main/assets/json/android_v1.json   bundled path-configuration fallback (mirrors the server)
app/src/debug/res/xml/network_security_config.xml   debug-only cleartext for 10.0.2.2 / localhost
app/src/test/kotlin/...     JVM unit tests (JUnit 4 + MockWebServer)
```

## Prerequisites

* Android SDK with platform `android-36` and build-tools 36.x (`~/Library/Android/sdk`). Point
  Gradle at it with `ANDROID_HOME` or a git-ignored `local.properties`:
  `sdk.dir=/Users/<you>/Library/Android/sdk`.
* **JDK 17+ (JDK 21 used here).** On this machine the system `java` shim is broken, so set
  `JAVA_HOME` explicitly before running Gradle:

  ```sh
  export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
  ```

  (Any directory that contains `bin/java` for JDK 17 or newer works.)
* No global Gradle needed: use `./gradlew` (downloads Gradle 9.8.2, verified by SHA-256).

## Build and test

```sh
cd native/android
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home

./gradlew assembleDebug          # app/build/outputs/apk/debug/app-debug.apk
./gradlew testDebugUnitTest      # JVM unit tests; report: app/build/reports/tests/testDebugUnitTest/index.html
./gradlew lintDebug              # Android Lint
./gradlew assembleRelease        # R8-minified; unsigned unless signing is configured (below)
```

Unit tests cover the pure-Kotlin parts:

* `OfflineQueueStoreTest` – `recorded_at` ordering (mixed `Z`/offset formats, ties, unparseable
  timestamps), batch limits, duplicate ids, persistence round-trip of opaque payloads,
  outcome removal + "needs attention" log, backoff growth/reset, failed writes, quarantine of
  corrupt files, `clear`, per-organization batching.
* `ReplayEngineTest` (MockWebServer + the production OkHttp transport) – ordered POSTs with
  `Authorization: Bearer`, `sent_at`, ≤ 100 ops per request; `applied`/`conflict`/`rejected`
  removed, other statuses and missing results kept; network error and 5xx kept with
  exponential backoff; other 4xx / malformed bodies kept; 401 → sign-in required and no retries
  until a new token is configured; not-configured; organization switch; `clear` wipes queue
  and token but keeps the device id.
* `WebCameraTest` – which page camera requests are granted, asked for (with the reason first or
  not), denied (another origin) or left to Hotwire.
* `SymbologyTest`, `ScanDebouncerTest`, `DeepLinksTest`, `UrlsTest`, `CredentialStoreTest`.

## Running on the emulator

1. Start the Rails app on the host (`bin/dev`, port 3000). The emulator reaches the host's
   `localhost` as **`http://10.0.2.2:3000`**, which is the debug `BASE_URL`. Debug builds allow
   cleartext HTTP to `10.0.2.2`, `localhost` and `127.0.0.1` only (release builds allow none).
2. Create/boot an emulator (or use Android Studio's Device Manager):

   ```sh
   sdk=~/Library/Android/sdk
   $sdk/cmdline-tools/latest/bin/avdmanager create avd -n magpie_api36 \
     -k "system-images;android-36;google_apis_playstore;arm64-v8a" -d pixel_7
   $sdk/emulator/emulator -avd magpie_api36 -camera-back virtualscene &
   ```
3. Install and launch:

   ```sh
   ./gradlew installDebug
   adb shell am start -n ca.bunker41.magpieinventory/com.example.magpie.main.MainActivity
   ```
4. Deep links (development scheme and App Link paths):

   ```sh
   adb shell am start -a android.intent.action.VIEW -d "magpie://s/ABC123" ca.bunker41.magpieinventory
   adb shell am start -a android.intent.action.VIEW -d "https://magpieinventory.com/o/acme/items" ca.bunker41.magpieinventory
   ```
   (The https form only opens the app without a chooser once App Links are verified; see below.)
5. WebView debugging is enabled in debug builds: `chrome://inspect` on the host.

**Physical device on the same machine:** `adb reverse tcp:3000 tcp:3000` and build with
`-Pmagpie.debugBaseUrl=http://localhost:3000` (localhost is already a cleartext exception).
For a LAN IP instead, also add that IP to `app/src/debug/res/xml/network_security_config.xml`.

**Camera scanning cannot be meaningfully verified on an emulator.** The emulator's virtual
scene camera can show a preview, but reliable barcode decoding, autofocus, torch and real
lighting need a physical device. On one, check the scanner heads' camera in the page: the CAMERA
prompt on the first press, the reason after turning it down once, and the full-screen scanner after
turning it down for good.

## Configuration

All values are Gradle properties (command line `-P…`, `~/.gradle/gradle.properties`, or
environment variables); nothing secret is committed.

| Property | Env var | Default | Used for |
|---|---|---|---|
| `magpie.debugBaseUrl` | `MAGPIE_DEBUG_BASE_URL` | `http://10.0.2.2:3000` | `BuildConfig.BASE_URL` (debug) |
| `magpie.releaseBaseUrl` | `MAGPIE_RELEASE_BASE_URL` | `https://magpieinventory.com` | `BuildConfig.BASE_URL` (release) |
| `magpie.appLinkHost` | `MAGPIE_APP_LINK_HOST` | `magpieinventory.com` | App Links intent-filter host + `BuildConfig.APP_LINK_HOST` |

Derived from `BASE_URL`: tab start locations (`/go/home`, `/go/items`, `/go/counts`,
`/go/more`), path configuration (`/configurations/android_v1.json`, with the bundled
`assets/json/android_v1.json` used until the remote copy downloads, then cached), and the
offline replay endpoint (`BASE_URL + api_base + /sync/mutations`; an absolute `api_base` is only
honoured on the same origin, so the token never goes to another host).

User agent: Hotwire's own string (`Hotwire Native Android; Turbo Native Android;
bridge-components: [barcode-scanner haptics offline-queue]; <Chromium UA>`) followed by
`Magpie Android/<versionName>`. Rails detects native requests by `Hotwire Native`.

## How the native pieces behave

### Navigation

* Bottom tabs: Home `/go/home`, Items `/go/items`, **Scan** (native action), Counts `/go/counts`,
  More `/go/more` (everything that isn't a tab, starting with Search). Each web tab has its own Hotwire navigator/WebView; hosts are created lazily
  the first time a tab is shown. Reselecting a tab pops it to its root. The bar hides in modal
  screens (path-configuration `context: modal`) and while the keyboard is open.
* Back: pops the current tab's stack; at a tab root it returns to Home; at Home's root it leaves
  the app.
* Loading: native progress indicator. Errors: native screen — "You're offline" (with a reminder
  that offline changes are saved) when there's no connection or the host can't be reached,
  server error / not found / generic otherwise — each with **Retry** (pull-to-refresh also works).

Why a custom `TabsController` instead of Hotwire's `HotwireBottomNavigationController`: the
library controller maps every menu item to a navigator, so it can't host an action item like Scan.
`TabsController` follows the same approach (and the same `presentation-context` modal check) and
adds the action item and lazy host creation.

### Scan tab (choice and why)

Tapping Scan evaluates JavaScript in the current tab's WebView that calls
`window.MagpieScanHeadPull()`: it presses SCAN on the page's scanner head on screen (the counter's,
the Scan page's, a stock screen's, a count list's or a barcode box's; ADR-081 to ADR-083), as the
iPhone app's Scan tab does. When nothing takes it (no head on screen, signed out, still loading),
the tab routes to `/go/scan?open=1`: the Scan page on the current tab (not a modal, per the path
configuration), its camera opening at once. All meaning of a code (lookup, unknown-code handling,
navigation) stays in Rails.

### The camera in the page (ADR-083)

The pages' scanner heads use the camera in the web view (getUserMedia), with their own reader,
flashlight and **Scan from a photo**, as in a browser; the web picks this for a user agent with
`Hotwire Native Android` and no `scan-head` component (`app/javascript/lib/camera_choice.js`).
`web/MagpieWebChromeClient.kt` (installed by `MagpieWebFragment.createWebChromeClient`) answers the
page's permission request:

* only `RESOURCE_VIDEO_CAPTURE` on its own, and only for the app's own origin (`AppConfig.baseUrl`);
  any other request is left to Hotwire's `HotwireWebChromeClient`, and another origin is denied;
* granted when the runtime `CAMERA` permission is; otherwise it's asked for, with the full-screen
  scanner's reason shown first (Continue / Not now) when `shouldShowRequestPermissionRationale`
  says so, and the page is granted or denied with the answer.

The decision is the pure `web/WebCamera.kt` (unit-tested in `WebCameraTest`). When the page still
can't have the camera (turned down, permanently denied, no camera), the head opens the full-screen
`barcode-scanner` below in its mode instead, and every head goes straight there after (until the
web view loads the app afresh); its denied panel links to Settings.

### `barcode-scanner`

The fallback for the pages' scanner heads (see above).

* `scan` `{ mode, continuous, title }` opens a full-screen `ScannerActivity` (CameraX
  `PreviewView` + ML Kit analyzer at ~1280×720, keep-only-latest backpressure).
* Single-shot: replies `{ code, symbology }` for the code nearest the centre and closes.
* Continuous: stays open, replies once per accepted code, ignores the same code repeated within
  1.5 s (per code, measured from the last accepted read — same semantics as the web scanner),
  plays a success haptic and updates an on-screen count per code; only codes overlapping the guide
  frame count, so neighbouring shelf labels aren't counted by accident. "Done"/close replies
  `{ cancelled: true }`.
* Torch toggle when the camera has a flash unit. Back camera, falling back to the front camera.
* `CAMERA` runtime permission: rationale panel when Android says to show one, denied panel with
  **Open Settings** when permanently denied (re-checks on return). Closing from the rationale or
  denied state replies `{ error: "camera_denied" }`; no camera / bind failure replies
  `{ error: "unavailable" }`.
* ML Kit formats map to the shared vocabulary: `qr_code, code_128, code_39, code_93, ean_13,
  ean_8, upc_a, upc_e, itf, data_matrix, pdf_417, aztec, codabar` (detector is limited to exactly
  these; anything else would be reported as `unknown`).

### `haptics`

`feedback { style: success | error | light }` → `View.performHapticFeedback` (`CONFIRM` /
`REJECT` / `CLOCK_TICK` on API 30+, older equivalents below), falling back to `Vibrator`
predefined effects (API 29+) or short one-shot pulses (API 28).

### `offline-queue`

| Event | Behaviour |
|---|---|
| `status` | `{ configured, organization, pending }`. `configured` is false when there's no token, after a 401, or when the token expires within 24 h — so the web view fetches a fresh one. |
| `device` | `{ device_id, device_name, platform: "android", app_version }`. `device_id` is a random UUID created once and kept in encrypted storage (survives sign-out). `device_name` is manufacturer + model (not the user-assigned device name). |
| `configure` | Stores `{ token, api_base, organization, expires_at }` in encrypted storage, clears "sign-in required"/backoff, triggers a replay. |
| `enqueue` | Persists `{ id, type, payload, recorded_at }` durably, *then* replies `{ id, status: "stored" }` (or `{ id, status: "error", error }` if it could not be stored). A duplicate id is kept once. |
| `clear` | Deletes the queue, the attention log, the token and the organization, and cancels background work. The only path that drops operations without a server outcome. |

Replay (`ReplayEngine`): `POST {BASE_URL}{api_base}/sync/mutations` with `Authorization: Bearer
<token>`, body `{ mutations: [{ id, type, payload, recorded_at }], sent_at }`, ops in
`recorded_at` order, ≤ 100 per request, batches sent sequentially.

* `applied` / `conflict` / `rejected` → removed. Conflicts and rejections are kept (last 50) in a
  "needs attention" log with the server's code/message: a Snackbar ("N offline changes need
  attention" → Review dialog) in the foreground, a notification in the background (only if
  notifications are allowed; the app doesn't prompt for it).
* Network error, 5xx, any other non-2xx/non-401, unreadable body, or no outcome for a whole
  batch → everything kept, exponential backoff (5 s doubling to 15 min in-process; WorkManager
  uses its own exponential policy from 30 s).
* 401 → queue kept, "sign-in required" set, no retries (even forced ones) until the web view
  sends `configure`; a Snackbar offers **Sign in**, which reloads the page so the web
  re-registers the device (or Rails shows sign-in).
* Ops are tagged with the organization configured when they were stored and only replayed with
  that organization's token, so switching organizations can't send org A's ops with org B's token
  (org B's server would otherwise reject them as not found and they'd be lost).

Triggers: `ConnectivityManager` default-network callback when a validated connection returns
(bypasses backoff), app foreground (`ProcessLifecycleOwner`), after `configure`, after `enqueue`
when online, and WorkManager — a unique one-time job (network-constrained, exponential retry)
enqueued whenever something is stored, plus an hourly periodic safety-net job while the queue is
non-empty. Runs are serialized with a mutex.

**Storage choice — JSON file, not Room.** The queue is one small document that is always read
and replayed in order, and payloads are opaque JSON that must round-trip unchanged. A single JSON
file written atomically (temp file + fsync + rename) in `noBackupFilesDir` needs no schema,
migrations or annotation processing, and keeps `OfflineQueueStore` testable on the plain JVM.
It lives in app-private internal storage: sandboxed per app and encrypted at rest by Android's
file-based encryption (credential-encrypted storage), excluded from cloud backup and device
transfer (`allowBackup=false`, `data_extraction_rules.xml`). It isn't additionally encrypted
because losing a Keystore key would then mean losing un-synced operations.

**Token storage — Android Keystore, not `EncryptedSharedPreferences`.** All of
`androidx.security:security-crypto` is deprecated (1.1.0), so `KeystoreSecretStore` uses the
maintained platform primitives directly: a non-exportable AES-256-GCM key in the Android Keystore
encrypts each value (bound to its key name as associated data); only IV + ciphertext go into a
private SharedPreferences file. An unreadable entry is discarded and the web view simply
registers the device again.

## Deep links / App Links

The `MainActivity` intent filters handle:

* `https://<magpie.appLinkHost>/s/*` and `/o/*` with `android:autoVerify="true"`;
* `magpie://…` (development): `magpie://s/<code>`, `magpie://o/<org>/…`, `magpie:///go/<tab>`.

Links are re-rooted on `BASE_URL` (only `/s/`, `/o/`, `/go/` paths are accepted; `..` segments are
normalized away) and routed into the current tab's navigator; on a cold start they wait until the
navigator is ready.

For App Links to verify, the server must serve
`https://<host>/.well-known/assetlinks.json` (HTTPS, `200`, `Content-Type: application/json`, no
redirects):

```json
[{
  "relation": ["delegate_permission/common.handle_all_urls"],
  "target": {
    "namespace": "android_app",
    "package_name": "ca.bunker41.magpieinventory",
    "sha256_cert_fingerprints": ["<SHA-256 of the signing certificate>"]
  }
}]
```

Use the fingerprint of the key that signs the installed APK: `keytool -list -v -keystore
release.jks -alias <alias>` for self-signed builds, or the **app signing key** fingerprint from
Play Console (Setup › App integrity) when using Play App Signing (include the upload/debug keys
too if you want those builds to verify). Check with
`adb shell pm get-app-links ca.bunker41.magpieinventory` and re-verify with
`adb shell pm verify-app-links --re-verify ca.bunker41.magpieinventory`.

## Signing (release)

No keystore or password is committed (`*.jks`, `*.keystore`, `keystore.properties` are
git-ignored). Provide all four values as Gradle properties or environment variables; if any is
missing, `assembleRelease` produces an unsigned APK.

```sh
export MAGPIE_SIGNING_STORE_FILE=/secure/path/magpie-upload.jks
export MAGPIE_SIGNING_STORE_PASSWORD=…
export MAGPIE_SIGNING_KEY_ALIAS=upload
export MAGPIE_SIGNING_KEY_PASSWORD=…
./gradlew bundleRelease   # defaults to https://magpieinventory.com; -Pmagpie.releaseBaseUrl=… -Pmagpie.appLinkHost=… for another host
```

(or `magpie.signing.storeFile`, `magpie.signing.storePassword`, `magpie.signing.keyAlias`,
`magpie.signing.keyPassword` in `~/.gradle/gradle.properties`). Use an App Bundle for Play: the
bundled ML Kit model ships native libraries for every ABI, so a universal APK is large (~33 MB
release); per-ABI splits from the bundle are much smaller.

## Push notifications (not implemented)

There is no push yet. The intended shape: add Firebase Cloud Messaging (`google-services.json`
per environment, never committed), obtain the FCM token natively, and register it with Rails —
either through a new bridge event (web posts it with the session cookie, like `device_token`) or
a token-authenticated `POST /api/v1/devices/push_token`. Notification taps should carry a path and
be routed through the same `DeepLinks` resolver. Needs a server endpoint and an Android 13+
`POST_NOTIFICATIONS` prompt at a sensible moment (the permission is already declared for the
offline "needs attention" notification).

## Release checklist

- [ ] `applicationId` is `ca.bunker41.magpieinventory` (the Kotlin `namespace` can stay). The launcher icon (`ic_launcher_foreground`, `ic_launcher_monochrome`) is generated from the brand artwork by `bin/rails brand:assets`.
- [ ] `magpie.releaseBaseUrl` / `magpie.appLinkHost` default to magpieinventory.com; serve `assetlinks.json` for that host with the Play app-signing fingerprint.
- [ ] Bump `versionCode`/`versionName` in `app/build.gradle.kts`.
- [ ] Configure signing via env/Gradle properties; build `bundleRelease`; keep the upload key out of the repo.
- [ ] Run `./gradlew testDebugUnitTest lintRelease` and fix any errors.
- [ ] Physical-device pass: sign-in, all tabs, back behaviour, modal forms, pull-to-refresh, offline error + Retry, deep links (cold and warm), scanner single-shot and continuous (several symbologies, torch, permission denied → Settings → back), haptics, offline queue (airplane mode → record → reconnect → server shows the ops once), app killed while offline → ops replayed by WorkManager, 401 path (revoke the device under Account › Security), sign-out clears the queue.
- [ ] Verify dark mode and font scaling; TalkBack labels on the scanner controls.
- [ ] Play Console: data safety form (camera for scanning on-device; photos the user uploads: item photos and the optional profile photo; device token; no ads/analytics), content rating, privacy policy URL, target audience.
- [ ] Play Console › App access: give the demo account, `demo@example.com` / `demo123` (ADR-046), and say it's shared and starts over nightly.
- [ ] Decide on push (above) before launch, or ship without.

## Verification status

Last run 2026-11-11 on macOS (Apple Silicon), JDK 21.0.13, Gradle 9.8.2 wrapper.

**Verified (actually run):**

| Check | Result |
|---|---|
| `./gradlew assembleDebug` (also with `--rerun-tasks --no-build-cache`) | BUILD SUCCESSFUL |
| `./gradlew testDebugUnitTest` | 49 tests, 0 failures, 0 errors, 0 skipped (7 classes) |
| Mutation spot-check | Breaking the debounce boundary and the 401 branch made the matching tests fail (then reverted) |
| `./gradlew lintDebug` | 0 errors, 17 warnings (targetSdk/compileSdk 36 by design, dependency bumps that need compileSdk 37, cosmetic) |
| `./gradlew assembleRelease` (R8 + resource shrinking, unsigned) | BUILD SUCCESSFUL |
| Packaged config (`aapt2 dump`) | Debug network config allows cleartext only to 10.0.2.2/localhost/127.0.0.1; release has none. App Links filter has `https` + `app.example.com` + `/s/`, `/o/`, `autoVerify=true` |

Emulator smoke test (API 36 `google_apis_playstore` arm64 image, headless, against a local
Rails dev server at `10.0.2.2:3000`, signed out):

* Cold launch with no crash; `/go/home` → Rails sign-in rendered with native toolbar and the five
  tabs; bundled path configuration loaded, then the remote one fetched.
* WebView user agent (read from the page): `Hotwire Native Android; Turbo Native Android;
  bridge-components: [barcode-scanner haptics offline-queue]; <Chromium UA> Magpie Android/0.1.0`.
* Scan tab with no bridge on the page → fell back to `/go/scan` (modal) → Rails redirected to
  sign-in (`replace_root`); Home stayed selected.
* `barcode-scanner` driven through the page's bridge: scanner opened with the requested title;
  system permission prompt → deny → rationale panel → deny again → "Camera access is off" with
  **Open Settings** (opened app settings) → permission granted → back → camera opened (CameraX log
  `Opened CameraId-10`, capture session started) → close → page received `{"cancelled":true}`.
  With permission revoked, closing from the denied panel → page received `{"error":"camera_denied"}`.
* `offline-queue` driven through the bridge: `status` / `device` replies correct; `enqueue` →
  `{id, status:"stored"}`, duplicate id stored once, JSON written to `no_backup/offline/queue.json`;
  `configure` with a deliberately invalid token → the real Rails API answered 401 → queue kept,
  `sign_in_required`, `status.configured=false`, "Sign in again to sync 1 offline change" banner.
  Secrets on disk are ciphertext only. Force-stop + relaunch: queue and (decrypted) organization
  intact; connectivity and foreground triggers fired; WorkManager job executed via JobScheduler and
  the periodic job was scheduled. `clear` → queue file deleted, only `device_id` left.
* `haptics` `feedback` message accepted (no crash; vibration itself not observable headless).
* Network off → Counts tab (lazily created navigator) → native "You're offline" screen → network
  on → **Retry** reloaded the page.
* Back at a tab root returns to Home. Deep links: warm `magpie://s/ABC123`, cold
  `https://app.example.com/o/acme/items?x=1` and cold `magpie://s/QR-42` all routed to
  `<base>/s/…` / `<base>/o/…`. (The first cold-start run crashed; fixed by delivering after the
  start destination has started, then re-tested.)
* Dark mode: native chrome and web content switch; activity recreation restored the selected tab
  and its navigators.

**Not verified:**

* Actual barcode decoding, continuous mode, the 1.5 s debounce on live frames, torch and
  autofocus — the headless emulator camera produced a black preview; this needs a physical device.
  The ML Kit format mapping and debounce logic are covered by unit tests only.
* Anything behind sign-in (no test account was used): the real web `MagpieNative.scan` path from
  the Scan tab, the web's `ensureConfigured` → device-token → `configure` flow with a valid token,
  successful replay with `applied`/`conflict`/`rejected` outcomes against the real server
  (covered by MockWebServer tests), the attention banner/dialog, modal forms and pull-to-refresh on
  signed-in pages.
* App Links verification (needs a real host serving `assetlinks.json`), release signing, physical
  devices, API 28–35 devices, tablets/foldables, TalkBack.
* Background replay after the app is killed while offline (WorkManager scheduling was observed,
  not an end-to-end offline → online delivery).

## Server-side follow-ups (not changed here)

* `app/javascript/controllers/scanner_controller.js` `externalScan()` reads `event.detail.format`,
  but the bridge controller dispatches `scanner:external` with `symbology`, so the native
  symbology is dropped on lookups. Suggested: `const { code, format, symbology, mode } = event.detail || {}`
  and `this.detected(code, symbology || format, { external: true })`.
* `app/javascript/lib/barcode_formats.js` normalizes BarcodeDetector's `pdf417` to `pdf417`, while
  the shared vocabulary (and the native apps) use `pdf_417`. Map `pdf417` → `pdf_417`.
* Serve `/.well-known/assetlinks.json` for the production host (see "Deep links / App Links").
* Optional: Android path-configuration rules could add `"uri": "hotwire://fragment/web/modal/sheet"`
  for screens that should open as bottom sheets (the app registers that destination).

## Known limitations

* compileSdk/targetSdk are pinned to 36 (per project requirements), which holds back some newer
  AndroidX libraries and OkHttp 5.4+ (they require compileSdk 37).
* The scanner is a separate activity, so the web page is stopped while scanning (replies are
  queued to the page via the bridge as usual). Continuous mode only counts codes overlapping the
  guide frame.
* The "needs attention" notification posts only if notifications are already allowed; the app
  never prompts for `POST_NOTIFICATIONS`.
* `TabsController` reads Hotwire's `presentation-context` navigation argument by key (the same
  check Hotwire's own bottom-navigation controller uses) because the accessor is library-internal.
* No push notifications (see above). No custom native screens beyond scanner/error/loading.
