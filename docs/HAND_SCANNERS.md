# Hand scanners and the scan path

How Magpie takes scans from every kind of scanner through one path (ADR-091), how a manufacturer's scanner can be
added later, and what has to be tried on real hardware before anyone says a scanner works.

**Status.** Keyboard-mode (HID) scanners are handled in the shared web app, with no change to the iOS or Android
builds. The automated tests drive the browser with keyboard events. **One physical scanner has been tried so far**
(2026-12-11): a generic Bluetooth scanner, on the web and in the iPhone and Android apps (the rows below). The owner
reports everything works on all three, including a scan with the cursor in a quantity box and scanning after leaving
the app and coming back. USB scanners and rugged devices (Zebra, Honeywell, Datalogic) are still untried: for those,
say "scanners that type like a keyboard should work", not that a model does, until their rows are filled in.

## 1. One path for every scan

Every source makes the same event (`app/javascript/lib/scan_events.js`, `scanDetail`):

| Field | What it is |
|---|---|
| `code` | the code exactly as read, a string: leading zeros, `/`, `$`, `-` and the rest kept (only spaces and control characters at the ends are trimmed) |
| `source` | `camera`, `photo`, `hand` (keyboard-mode scanner), `native` (an app's full-screen scanner), or an adapter's name |
| `symbology` | the barcode's kind when the source knows it (`lib/barcode_formats`), else `null`; keyboard-mode scanners can't say |
| `deviceId` | which scanner, when the source can tell; keyboard-mode scanners can't |
| `mode` | what it's for on this page (`count`, `receive`, `lookup`, `use`, `waste`, …: `data-scan-mode`) |
| `at` | when it was read (ms since 1970) |
| `id` | unique to this one scan |

```
camera / photo ─ scan_head_controller ──────────────────────────────┐
hand scanner ─── keyboard_scanner_controller ─┐                     │
app scanner ──── bridge/barcode_scanner ──────┼─ scanner:external ──┤
adapter ──────── window.MagpieScanner.receive ┘   (scanner_controller: once per id)
                                                   │ count, receive → scanner:scanned ─→ count_session, receive
                                                   │ other modes   → scanner:handed  ─→ the scanner head on screen
                                                   └ nothing took it → POST /scan, or the Scan page
```

* The same code twice is two scans: five boxes scanned is five. What's never done twice is **one scan**: routing
  (`scanner_controller`), counting (`count_session`) and receiving (`receive`) each take an `id` once
  (`firstTime(id, step)`).
* Counting and receiving save through the outbox as they always have (offline, replayed with an idempotency key, so
  a scan sent again after a timeout is applied once). Nothing about a scan's source changes that.

## 2. Keyboard-mode scanners (HID)

USB and Bluetooth scanners, and rugged Android phones' built-in scanners set to keyboard output ("keystroke" or
"keyboard wedge"), type each code as keys. `keyboard_scanner_controller` (on `<body>`) listens as each key goes down,
in the capture phase, before the field or button it's going to acts on it.

**A scan or typing?** (`lib/hand_scanner`, `HandScanReader`) A burst is a scan when its characters come faster than a
person types (on average under 45 ms apart), it's at least 4 characters long, and it ends with Enter or Tab (or, for a
scanner set to send nothing after a code, the characters stop). A held key (`repeat`) and keys with Ctrl, Alt or ⌘ are
never a scan. Shift is ignored (scanners press it for capitals).

**Where the cursor is** decides what a scan does:

| Cursor | What happens |
|---|---|
| nowhere that takes typing (or on a button or checkbox) | the page's scan; mid-scan keys don't reach the page, so `/` in a code doesn't jump to Search and a space doesn't press a button |
| a number box (`inputmode="decimal"`, `type="number"`, or `data-hand-scan="capture"`) | a barcode is never a quantity: the box is put back as it was and the scan is the page's; on a page that takes no scans, a toast says what was scanned |
| any other box (search, a barcode box, notes, serial numbers) | the scanner types into it, as a keyboard would (`data-hand-scan="type"` marks a box that should, whatever its kind) |

A page with a form that has unsaved changes isn't left for a scan: a toast says so.

**If a scan is taken for typing** (a scanner slower than the setting allows), its code lands in the box with the
cursor. In a count's boxes (list, one at a time, packs), a number that's only digits (4 or more) and is the barcode of
something on the count, over 1,000,000 (the most a count can be), or starting with 0 isn't saved: the box goes back
and a question offers **Count it as a scan** or, when it could be a real count, **Save it as the count**
(`count_session_controller#barcodeAsked`). Other forms' number boxes have no such check; they're saved with a button.

**Android input methods.** Some Android keyboards send `Unidentified` as the key and the character as the text about
to go in. In a number box, the controller reads that text from `beforeinput` too. With nothing focused there's no
`beforeinput`, so such keys can't be read there.

**Settings, per device** (Your account → Hand scanner, `localStorage["magpie:hand-scanner"]`): how a code ends
(Enter or Tab, Enter, Tab, or a pause), a prefix and suffix to remove, the time between characters (10–150 ms) and the
shortest code (2–40). The card's test box says what a scan came in as (characters, speed, ending) and what to change.
A prefix or suffix is removed only from scans Magpie takes itself; typed into a box, the scanner's characters go in as
sent.

**Ready.** Once a hand scanner has scanned on a device, the scanners on screen say "Ready for your hand scanner", or,
with the cursor in a box that takes typing, "Your hand scanner types into the box" (`shared/_hand_ready`).

## 3. Adding a manufacturer's scanner later

Zebra DataWedge (intent output) and the Zebra Scanner SDK, Infinite Peripherals (IPC), Socket Mobile CaptureSDK,
Honeywell, KOAMTAC, Datalogic and Opticon each have their own SDK or broadcast. None of that is in Magpie. When one is
wanted, it's an **adapter**: native code that reads that scanner and hands each code to the page as a scan event. No
inventory code changes.

* **In the iOS or Android app**: a bridge component (like `barcode-scanner`, docs/NATIVE.md) whose web half calls
  `window.MagpieScanner.receive({ code, symbology, source: "<adapter>", deviceId })`, or that dispatches
  `scanner:external` with the same detail. An adapter that runs script in the web view without a component can call
  `window.MagpieScanner.receive` directly once `document.body.dataset.scannerReady` is set.
* Give `source` the adapter's name, `symbology` in the shared vocabulary, and `deviceId` when the SDK has one. Leave
  `id` out unless the SDK gives each read its own id (then pass it, so a read delivered twice is counted once).
* **Keep proprietary code out of the open-source core.** A manufacturer's SDK goes in a separate native module or
  build flavour, outside this repository if its licence doesn't allow it here; the core only knows the event.
* Before writing an adapter, try the scanner in keyboard mode: many rugged devices (Zebra DataWedge keystroke output,
  Honeywell and Datalogic wedge) work that way with nothing added.

## 4. Known limits

* A keyboard-mode scanner can't say which barcode kind it read or which scanner it is.
* The scanner's keyboard language has to match the device's: a scanner set to US English on a French keyboard types
  other characters for some symbols. That's set on the scanner (its setup barcodes), not in Magpie.
* iOS shows no on-screen keyboard while a Bluetooth keyboard (or scanner) is connected; tap the keyboard button in the
  shortcut bar to bring it back.
* In a box that takes text, the scanner types its prefix and suffix too.
* A scanner whose keys arrive as `Unidentified` (some Android setups) is only read with the cursor in a number box.
* Only one physical scanner has been tried: a generic Bluetooth scanner (2026-12-11, the checklist below). USB
  scanners and rugged devices haven't been.

## 5. Physical hardware checklist

Try each on a real device before saying it works, and fill in the row (who, when, what happened). For each device,
use a count with at least two items, one with a barcode that starts with zeros (`0012345`), one with symbols
(`A/B-12$`).

**The steps (S1–S12):**

1. Pair or plug in the scanner. Your account → Hand scanner → test box: scan; it says "Read as a scan" and shows the
   code exactly, zeros and symbols included. Note the speed it shows.
2. On a count (list), with nothing focused: scan an item; it's counted and the strip shows it.
3. Scan the same item five times quickly; it counts five.
4. Type a number in a line's box and press Enter (the cursor moves to the next line); scan; the scanned item is
   counted and the box keeps its number.
5. Click in Search on the count; scan; the code is typed into Search, nothing counted.
6. One at a time (the counter): scan; it counts and moves to that item.
7. Scan a code that isn't anything; it's kept to be named.
8. Turn on airplane mode, scan three times, turn it off; the count gets three, once.
9. Update stock (choose an item): scan; the item is chosen.
10. Receive an order with serial numbers: click in a Serial numbers box, scan; a serial is added on its own line.
11. Put the app in the background and back (or lock and unlock); scan; it works first time.
12. The scanner's own beep and Magpie's tone/haptic both come; the "Ready for your hand scanner" line shows.

| Device and system | Browser or app | Scanner and connection | Steps passed | Notes | Tried by, date |
|---|---|---|---|---|---|
| Mac, macOS | Chrome | USB HID | | | |
| Mac, macOS | Safari | Bluetooth HID | | | |
| Windows PC | Edge or Chrome | USB HID | | | |
| iPhone, iOS 17+ | Magpie app | Bluetooth HID | | | |
| iPhone (iOS version not recorded) | Magpie app | Generic Bluetooth scanner (BLE) | All, as the owner reports | Model not recorded | Owner, 2026-12-11 |
| iPhone, iOS 17+ | Safari / installed web app | Bluetooth HID | | | |
| iPad, iPadOS 17+ | Magpie app | Bluetooth HID | | | |
| Android phone, 13+ | Chrome / installed web app | Bluetooth HID | | | |
| Android phone, 13+ | Magpie app | USB-C (OTG) HID | | | |
| Android phone (version not recorded) | Magpie app | Generic Bluetooth scanner (BLE) | All, as the owner reports | Model not recorded | Owner, 2026-12-11 |
| Not recorded | Web browser (which one not recorded) | Generic Bluetooth scanner (BLE) | All, as the owner reports | Model not recorded | Owner, 2026-12-11 |
| Zebra TC-series | Chrome / installed web app | built-in, DataWedge keystroke output | | | |
| Zebra TC-series | Magpie app | built-in, DataWedge keystroke output | | | |
| Honeywell CT-series | Chrome | built-in, keyboard wedge | | | |
| Datalogic Memor | Chrome | built-in, keyboard wedge | | | |
| Socket Mobile S700/S740 | Magpie app (iOS) | Bluetooth, HID mode | | | |

For a scanner that fails S1 as "reads as typing", raise Time between characters to what the test suggests and try
again; record the setting that worked in Notes.
