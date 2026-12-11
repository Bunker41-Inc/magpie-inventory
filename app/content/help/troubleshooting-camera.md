---
title: "The camera won't scan"
summary: "What each scanner message means, how to allow the camera, and how to keep working when it won't read."
chapter: troubleshooting
position: 1
learn:
  - What each message on the scanner means, and what to do about it.
  - How to allow camera access in your browser.
  - How to get a hard-to-read code to scan.
  - How to keep working without the camera, by typing or from a photo.
keywords: [camera, permission, not working, blocked, denied, scan, scanner, black screen, barcode won't scan, qr code, flashlight, torch, https, secure, no camera, not recognized, unknown barcode, wrong camera]
---
When the scanner can't do something, a line of text under it says why. Start with that message: it tells you which of the problems below you have. Each one ends with what to do instead on that screen, such as typing the code, searching for the item or tapping +1.

## What the message means
| Message | What it means | What to do |
|---|---|---|
| **Camera access is blocked. Allow it in the browser's settings, scan a photo, or …** | The browser or the device isn't letting Magpie use the camera. | [Allow the camera](/help/troubleshooting-camera#allow-the-camera), or use **Scan from a photo**. |
| **Magpie isn't allowed to use the camera. Turn it on in Settings › Magpie, scan a photo, or …** | In the iPhone app, camera access is off for Magpie. | Turn on **Camera** in **Settings › Magpie**. |
| **No camera was found. Scan a photo, or …** | The browser couldn't open a camera: the device has none, or another app is using it. | Close other apps that use the camera and try again, or [scan without the camera](/help/troubleshooting-camera#scan-without-the-camera). |
| **The camera needs a secure (https) connection here. Scan a photo, or …** | The page wasn't opened over a secure connection, or the browser doesn't offer the camera to web pages (some apps' built-in browsers don't). | Open Magpie from its usual https address in Safari, Chrome, Edge or Firefox. |
| **The camera couldn't start. Scan a photo, or …** | In the iPhone app, the camera didn't start. | Close the scanner and open it again. |
| **Nothing read. Hold the red line across the barcode, then press SCAN again.** | The camera is working, but no code was across the red line when you pressed **SCAN**. | See [Help it read the code](/help/troubleshooting-camera#help-it-read-the-code). |
| **No barcode found in that photo. Try a closer, sharper picture.** | A photo was chosen, but no code could be read in it. | Take a closer, sharper photo, with the code flat and well lit. |

![The Scan page's scanner on a phone with camera access blocked: the message under it and Scan from a photo](camera-blocked-phone "When the camera can't start")

When a code is read but nothing in Magpie has it, the scanner's light goes amber and its strip says **We don't recognize** and the code. See [When a code is unknown](/help/troubleshooting-camera#when-a-code-is-unknown).

## Allow the camera
If you tapped **Don't allow** once, the browser remembers it. Change it back, then close the scanner with **×** and open it again. Reload the page if the camera still doesn't start. The steps below come from the browsers themselves, and the wording can differ by version.

- **iPhone and iPad:** in Safari, tap the page settings button at the left of the address bar, then **Website Settings**, and set **Camera** to **Allow** or **Ask**. You can also check **Settings › Apps › Safari › Camera** on newer versions of iOS, or **Settings › Safari › Camera** on older ones.
- **Android:** in Chrome, tap the icon at the left of the address bar, then **Permissions** (or **Site settings**), and allow **Camera**. If it's still blocked, check that Chrome itself may use the camera in the phone's **Settings › Apps › Chrome › Permissions**.
- **Computer:** in Chrome or Edge, click the icon at the left of the address bar and allow **Camera**. On a Mac, also check **System Settings › Privacy & Security › Camera** for the browser.

On a work phone, your organization's device settings may block the camera for the browser. Ask whoever manages the phone.

## Help it read the code
When the camera picture shows but nothing happens:

- **Line it up.** Hold the red line across the whole barcode, a hand's width away, then press **SCAN**. A QR code just needs to be in the window.
- **Add light.** Tap the flashlight button at the top left of the camera window. It only appears on devices whose browser can turn the light on.
- **Avoid glare.** Tilt shiny or curved labels so the light doesn't wash out the bars, and flatten crumpled ones.
- **Black picture?** Close the scanner with **×** and open it again. Magpie lets go of the camera when you switch to another app, so the scanner is shut when you come back; another app holding on to the camera can leave the picture black.

Magpie uses the back camera.

Magpie reads the common barcode types, including UPC, EAN, Code 128, Code 39 and QR codes. A badly printed or damaged label may not scan at all; type the code instead and print a new label. See [Printing labels](/help/printing-labels).

## Scan without the camera
- **Scan from a photo**: when the camera can't start, the scanner offers it. Take a picture of the code, or choose one you already have, and Magpie reads the code from it, as if scanned. This works even when camera access is blocked.
- **Type it**: on the Scan page, type the code under the scanner and tap **Look up**. In a barcode box, type the code into the box. On the stock screens, search for the item under the scanner.

A hand-held barcode scanner that types what it scans can be used instead, with no camera at all. See [Phones, tablets and computers](/help/devices#hand-held-barcode-scanners). On a counting screen you can also type how many you see on each line.

## When a code is unknown
**We don't recognize** means no item or place in this organization has that code. Nothing was changed. You can:

- Tap **Create an item with this barcode** to start a new item with that barcode. Only people who can add items see it.
- Add the code to an item you already have, from the barcodes on that item's page.
- Press **SCAN** again if it read the wrong code.

On a count, an unknown code isn't lost: it's saved with what you counted under **New codes found**, to name later. See [Your first count](/help/getting-started#name-the-new-codes).

A few things to know about matching:

- A 12-digit UPC and the same code as a 13-digit EAN (with a leading zero) are treated as the same code.
- Other codes, such as QR codes and Code 128, must match exactly, including upper and lower case. Check the case when you type one.

## A scan counted twice, or not at all
On a count, each press of **SCAN** reads one code and counts it once, so pressing twice on the same label counts it twice. Undo on the scanner's strip takes the last scan back off. To count many of the same thing, type the total on its line, or set **Each scan counts** before you scan.

A hand-held scanner counts every trigger pull, even the same code twice in a row.

If a scan on a count says to choose where you're counting, the item is in more than one place in the count: pick a place under **Counting at**, or scan the place's label first. See [Counting your inventory](/help/counting).
