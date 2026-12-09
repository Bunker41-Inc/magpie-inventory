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
When you open the scanner, a line of text under the camera picture says what it's doing. Start with that message: it tells you which of the problems below you have.

## What the message means
| Message | What it means | What to do |
|---|---|---|
| **Starting camera…** | Magpie is waiting for the camera, or for you to allow it. | If the browser asks to use the camera, allow it. |
| **Point the camera at a barcode or QR code** | The camera is ready. | Hold the code inside the frame. See [Help it read the code](/help/troubleshooting-camera#help-it-read-the-code). |
| **Camera access is blocked. Allow camera access in your browser settings, or type the code below.** | The browser or the device isn't letting Magpie use the camera. | [Allow the camera](/help/troubleshooting-camera#allow-the-camera). |
| **No camera was found. Type the code below or upload a photo.** | The browser couldn't open a camera: the device has none, or another app is using it. | Close other apps that use the camera and try again, or [scan without the camera](/help/troubleshooting-camera#scan-without-the-camera). |
| **The camera needs a secure (https) connection. Type the code below instead.** | The page wasn't opened over a secure connection. | Open Magpie from its usual https address, not a copied or shortened link. |
| **This browser can't use the camera. Type the code below or upload a photo.** | The browser doesn't offer the camera to web pages. This happens in some apps' built-in browsers. | Open Magpie in Safari, Chrome, Edge or Firefox, and keep the browser up to date. |
| **The scanner couldn't start. Type the code below instead.** | The scanning part of the page didn't load, usually because of a weak connection. | Reload the page and open the scanner again. |
| **No barcode found in that photo. Try a closer, sharper picture.** | A photo was chosen, but no code could be read in it. | Take a closer, sharper photo, with the code flat and well lit. |
| **You're offline — scanning to look up items needs a connection.** | Looking a code up needs the internet. | Reconnect. Scanning on a count you've already opened keeps working offline. |
| **Something went wrong looking that up. Try again.** | The lookup didn't reach Magpie. | Scan again. If it keeps happening, check your connection. |

When a code is read but nothing in Magpie has it, the scanner says **We don't recognize** and shows the code instead. See [When a code is unknown](/help/troubleshooting-camera#when-a-code-is-unknown).

![The scanner on a phone without a camera: the message No camera was found, a box to type a code with Go, and Scan from a photo](camera-no-camera-phone "When the camera can't start")

## Allow the camera
If you tapped **Don't allow** once, the browser remembers it. Change it back, then close the scanner and open it again. Reload the page if the camera still doesn't start. The steps below come from the browsers themselves, and the wording can differ by version.

- **iPhone and iPad:** in Safari, tap the page settings button at the left of the address bar, then **Website Settings**, and set **Camera** to **Allow** or **Ask**. You can also check **Settings › Apps › Safari › Camera** on newer versions of iOS, or **Settings › Safari › Camera** on older ones.
- **Android:** in Chrome, tap the icon at the left of the address bar, then **Permissions** (or **Site settings**), and allow **Camera**. If it's still blocked, check that Chrome itself may use the camera in the phone's **Settings › Apps › Chrome › Permissions**.
- **Computer:** in Chrome or Edge, click the icon at the left of the address bar and allow **Camera**. On a Mac, also check **System Settings › Privacy & Security › Camera** for the browser.

On a work phone, your organization's device settings may block the camera for the browser. Ask whoever manages the phone.

## Help it read the code
When the camera picture shows but nothing happens:

- **Fill the frame.** Move closer until the code fills most of the white box, then hold still for a moment.
- **Add light.** Tap the flashlight button at the top of the scanner. It only appears on devices whose browser can turn the light on.
- **Use the right camera.** Magpie starts with the back camera. If the device has more than one, a **Camera** menu appears at the top of the scanner so you can choose another.
- **Avoid glare.** Tilt shiny or curved labels so the light doesn't wash out the bars, and flatten crumpled ones.
- **Black picture?** Close the scanner and open it again. Magpie lets go of the camera when you switch to another app, and starts it again when you come back to an open scanner; another app holding on to the camera can leave the picture black.

Magpie reads the common barcode types, including UPC, EAN, Code 128, Code 39 and QR codes. A badly printed or damaged label may not scan at all; type the code instead and print a new label. See [Printing labels](/help/printing-labels).

## Scan without the camera
Every scanner has two other ways in:

- **Or type a code**: type the code and tap **Go**. It does exactly what a scan would.
- **Scan from a photo**: take a picture of the code, or choose one you already have, and Magpie reads the code from it. This works even when camera access is blocked.

A hand-held barcode scanner works too, with no camera at all. See [Phones, tablets and computers](/help/devices#hand-held-barcode-scanners). On a counting screen you can also type how many you see on each line.

## When a code is unknown
**We don't recognize** means no item or place in this organization has that code. Nothing was changed. You can:

- Tap **Create item** to start a new item with that barcode. Only people who can add items see it.
- Add the code to an item you already have, from the barcodes on that item's page.
- Tap **Scan again** if it read the wrong code.

On a count, an unknown code isn't lost: it's saved with what you counted under **New codes found**, to name later. See [Your first count](/help/getting-started#name-the-new-codes).

A few things to know about matching:

- A 12-digit UPC and the same code as a 13-digit EAN (with a leading zero) are treated as the same code.
- Other codes, such as QR codes and Code 128, must match exactly, including upper and lower case. Check the case when you type one.

## A scan counted twice, or not at all
On a count, after the camera reads a code it ignores that same code for about a second and a half. If the code is still in view after that, it's counted again. Move on to the next label after each beep. To count many of the same thing, type the total on its line, or set **Each scan counts** before you scan.

A hand-held scanner counts every trigger pull, even the same code twice in a row.

If a scan on a count says to choose where you're counting, the item is in more than one place in the count: pick a place under **Counting at**, or scan the place's label first. See [Counting your inventory](/help/counting).
