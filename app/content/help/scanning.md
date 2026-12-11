---
title: "Scanning barcodes and QR codes"
summary: "Scan with your phone or computer camera, a hand scanner that types, or by typing the code."
chapter: scanning
position: 1
learn:
  - How to look things up with the Scan page's scanner, and what to do when the camera can't start.
  - How hand scanners that type like a keyboard work in Magpie.
  - What a scan does on each screen, from looking up an item to choosing one on the stock screens, counting, filling in a barcode box and adding serial numbers when receiving.
  - Which barcode formats Magpie reads, and why a UPC-A and an EAN-13 can be the same code.
  - What happens when Magpie doesn't recognize a code.
keywords: [scan, scanner, scanning, barcode, qr, qr code, camera, webcam, usb, bluetooth, handheld, hand scanner, wedge, keyboard, laser, upc, ean, gtin, code 128, data matrix, flashlight, torch, sku, serial number, unknown barcode]
---
Magpie reads barcodes and QR codes with the camera of your phone, tablet or computer, with a hand scanner that types like a keyboard, or from a code you type. In the iPhone and Android apps, the same scan buttons open the app's own scanner ([Using Magpie on your devices](/help/devices)).

## Scan with the camera
The round button in the middle of the tab bar on a phone (the **Scan** tab in the iPhone app), **Scan** on Home, and the scan buttons on **Search** and the item list open the **Scan** page with its camera on. It's the same scanner as the one on a count: the camera in a window, a strip under it that says what you scanned, and a **SCAN** button. Nothing you scan here changes anything.

1. Hold the red line across the barcode or QR code.
2. Press **SCAN**. Each press reads one code.
3. The light goes green and the strip shows what it is: an item's name, picture, SKU, where most of it is and how many are on hand, or a place's name. A serial number shows its item, the serial number and whether it's in stock, checked out, retired or lost.
4. Tap what it shows to open it, or press **SCAN** again for the next code.

While the Scan page is open, the tab bar's scan button presses **SCAN** too, and so do the iPhone app's side buttons. The three codes before the last one are listed under the scanner, under **Before that**, so you can go back to them.

If nothing is read in a couple of seconds, the scanner says so: hold the red line across the barcode and press **SCAN** again. The camera turns off with **×**, when you go to another page or when you leave the app. Opened any other way, the page starts with the scanner shut: tap it to open the camera.

Under the scanner, **Type a code** and **Look up** show a typed code in the same strip, for a label that won't scan. On a computer the cursor starts in the box.

### On the stock screens and when receiving
**Update stock**, **Move stock**, **Check out**, **Add what came in**, **Use stock** and logging waste have the same scanner where you choose the item, above the search box. It starts shut, so the camera only turns on when you want it: tap it, or press **SCAN**, to open the camera, then press **SCAN** to read the item's code.

- The light goes green, the strip shows the item's name, and the screen carries on with that item.
- A place's label on Update stock, Add what came in or Move stock starts there, as before; the strip shows the place until you scan or search for the item. On the other screens the strip says it's a place, and nothing is chosen.
- A code that isn't anything turns the light amber: the strip says "We don't recognize" and the code, with **Create an item with this barcode** for people who can add items, and the scanner stays ready for the next.

You can still search by name, part number or barcode under the scanner.

When you receive an order that has items with serial numbers, one scanner sits above the order's lines, and its strip says where scans go. Choose **Scan** beside an item's **Serial numbers, one per line** box, or click in the box, to send scans there (with only one such item on the order, they go there already); **Scan** opens the camera too. Each press of **SCAN** adds one serial number to that box, and the strip shows the serial number, the item it went to and how many are entered. The camera stays open between presses. The light goes amber, and nothing is added, for a serial number that's already in the list for that item, and for a scan before you've chosen an item.

On these screens, too, the tab bar's scan button and the iPhone app's side buttons press **SCAN**.

### Next to a barcode box
The scan button next to a barcode box, on an item's page under **Barcodes** and on the new item form, opens the same scanner under the box, its camera on. Press **SCAN**: the code goes into the box, and the scanner puts itself away. If nothing is read, the light goes amber and the scanner stays out for another go. Press the scan button again to put it away without scanning.

![The new item form on a phone with the Barcode box's scanner open under it](scanning-barcode-box-phone "A barcode box's scanner")

### On a count's list
A count's list has the same scanner at the top. **Scan to count**, under **Have barcodes? Scan them**, opens its camera, and so does tapping it. Each press of **SCAN** counts one scan:

- The list jumps to the item's line and marks it, and the strip under the scanner shows the item and whether it's saved.
- A place's label switches where you're counting.
- A code that isn't in the count turns the light amber, and it's kept to name later.

On a count with nothing on it yet, **Scan the first item** opens it too. See [Counting your inventory](/help/counting).

### Flashlight
When the camera has a light that the browser can turn on, a flashlight button shows at the top left of the camera window. Tap it to turn the light on, and again to turn it off. It goes off with the camera.

### When the camera can't start
The scanner says why, and offers **Scan from a photo** under it: take a picture of the code, or choose one you already have, and Magpie reads the code from it as if scanned. This works without camera permission.

- "Camera access is blocked": allow the camera for this site in your browser settings.
- "Magpie isn't allowed to use the camera" (in the iPhone app): turn on **Camera** in **Settings › Magpie**.
- "The camera needs a secure (https) connection": the camera only works on a secure address.
- "No camera was found": use **Scan from a photo**, or type the code (on the Scan page and in a barcode box) or search for the item.

More fixes are in [The camera won't scan](/help/troubleshooting-camera).

> Note: Offline, the Scan page still opens on a device that has been online since signing in, and looks codes up in the device's copy of your items and places: what it finds says **on this device**. Anything else, such as a serial number, needs a connection, and the strip says so. The stock screens' scanner finds the item on the device too ([Working without a connection](/help/working-offline)), and receiving adds serial numbers with no connection. A barcode box's scanner fills in the box offline too, and a hand scanner's code on a screen without a scanner opens the Scan page, which looks it up on the device. Counting keeps working offline and sends when you're back ([Counting without a connection](/help/counting-offline)).

## Use a hand scanner
Magpie takes scans from USB and Bluetooth scanners that type what they scan, like a keyboard, and from the built-in scanners of rugged Android phones set to type what they scan, on any screen. A generic Bluetooth scanner has been checked with Magpie, in a web browser and in the iPhone and Android apps. USB scanners, rugged phones' built-in scanners and other models haven't been checked yet, so try yours with the test under **Hand scanner** in **Your account** before you rely on it. Most should need nothing set up in Magpie: the scanner sends Enter (or Tab) after each code, which most do out of the box, and codes need at least four characters. Once you've scanned with one, the scanners on screen say **Ready for your hand scanner**.

- **When the cursor is in a text box** (a search box, **Add a barcode**, a serial number box, notes), the scanner types into it like a keyboard. On **Search**, the cursor starts in the box, so a scan searches for the code.
- **When the cursor is in a number box**, like a count line's quantity, a barcode is never the number: the box keeps what it had, and the scan counts or chooses the item as it would anywhere else on the screen. On a screen that doesn't take scans, Magpie says what was scanned and leaves the box alone.
- **Anywhere else**, Magpie treats it as a scan for the screen you're on, the same as that screen's own scanner, and its strip shows it: on a count you're counting, it counts; where a screen asks for an item (**Update stock**, **Log waste**, **Use on a job**), it chooses the item; when receiving an order, it adds a serial number; on the **Scan** page, it shows what the code is. On other screens it looks the code up and opens the item or place, or the **Scan** page when nothing has that code. If you've started filling in a form, Magpie stays on it and says so.

If a scan lands in a count's box as a number anyway (a scanner can type too slowly to be told from a person), Magpie doesn't save a number that's the barcode of something on the count, is bigger than a count can be, or starts with 0. It asks instead: **Count it as a scan**, or **Save it as the count** if that really is how many there are.

Each trigger pull is one scan, so scanning five identical items counts five. Scans count without a connection too, and are sent once when it's back.

### Test or set up your scanner
In **Your account**, under **Hand scanner**, click in **Test your scanner** and scan something. Magpie says whether it read a scan, shows the code exactly as it came in (leading zeros included), and how fast the characters came. If it says the scan reads as typing, or ended with the wrong key, it says what to change:

- **Each code ends with**: Enter or Tab (the usual), only one of them, or nothing, for a scanner set to send nothing after a code.
- **Time between characters**: some Bluetooth scanners type more slowly; raise it to what the test suggests.
- **Prefix to remove** and **Suffix to remove**: characters your scanner is set to add before or after every code.
- **Shortest code**: codes shorter than this are taken as typing.

These are kept on the device, since that's what the scanner is paired with. If a scanner types the wrong symbols, set its keyboard language to match the device's, using the setup barcodes in its manual.

> Tip: On the receiving screen, a scan goes into the **Serial numbers, one per line** box you last clicked in or chose **Scan** beside, or the only one on the order. Each scan adds one serial number on its own line, the scanner's strip says which item it went to, and Magpie stays on the receiving screen.

## What a scan does
What happens depends on where you scan. On the screens below that have their own scan button, the tab bar's scan button and a hand scanner work like it.

| Where you scan | What happens |
|---|---|
| The tab bar, **Scan** on Home, and the scan buttons on **Search** and the item list (the **Scan** page) | Shows what the item or place is, under the scanner, and stays ready for the next code. |
| A hand scanner on Home, **Search**, the item list and other pages without their own scanner | Opens the item or place. A serial number opens its item. A code that's nothing opens the **Scan** page, which says so. |
| **Update stock** (its scanner) | Opens Update stock for the item. A place label starts it at that place. |
| **Move stock** (its scanner) | Opens Move stock for the item. A place label moves stock from that place. |
| **Check out** (its scanner) | Opens the check-out for that item. |
| A count you're counting (the counter's or the list's **SCAN**) | Counts the item where you're counting. A place label switches where you're counting. The camera stays open. |
| Receiving (its scanner, after **Scan** beside an item with serial numbers) | Adds the serial number to that line, and says so on the strip. The camera stays open. |
| The scan button next to a barcode box (its scanner) | Fills in the box with the code. |
| Crew buttons such as **Log waste**, **Use on a job** or **Add what came in** (their scanner) | Opens that form with the item chosen. |

See [Counting your inventory](/help/counting) and [Crew screens](/help/crew-screens).

## What a code can match
Magpie looks for a code in this order, only in the organization you're in:

1. An item's or place's own label code, the one printed on Magpie labels (shown as **Label code** on an item and **Location code** on a place). A QR label's link counts as its code.
2. A barcode added to an item. A barcode added for a pack (a case of 12, say) counts the whole pack on a count.
3. A serial number.
4. An item's SKU.

Serial numbers and SKUs match whatever the capitals. Other barcodes must match exactly, because QR and Code 128 contents can tell capitals apart. Archived items aren't found, and nor are places you haven't been given.

To give an item more barcodes, open it and use **Add a barcode** under **Barcodes**: type the code or tap the scan button beside the box, then **Add**. A barcode can belong to only one item. See [Adding and editing items](/help/adding-items).

## Barcode formats
The camera reads QR codes, Data Matrix, Aztec, PDF417, Code 128, Code 39, Code 93, ITF, EAN-13, EAN-8, UPC-A and UPC-E. Some browsers also read Codabar. A hand scanner reads whatever it was built for, since it types the code.

### UPC-A and EAN-13
A UPC-A barcode is an EAN-13 with a leading zero, and shop scanners often report one as the other. Magpie treats product barcodes (UPC-A, EAN-13, EAN-8 and GTIN-14) with a valid check digit as the same number however many leading zeros they have. So **012345678905** and **0012345678905** find the same item, whichever one you saved. Because they're the same code, you can't give those two forms to different items.

A UPC-E barcode (the short one on small packages) is matched to its full UPC-A form when the scanner says it's UPC-E. An eight-digit code with no format is tried both ways.

![An item page opened by scanning a 12-digit UPC-A code, with the item's 13-digit EAN barcode listed under Barcodes](scanning-upc-ean "UPC-A and EAN-13 match")

## When a code isn't recognized
Nothing changes. On the Scan page and the stock screens' scanner the light goes amber and the strip says "We don't recognize" and the code; people who can add items also get **Create an item with this barcode**, which opens a new item with that barcode filled in. A hand scanner's code on a screen without a scanner opens the Scan page, which says the same. To give the code to an item you already have, open the item and add it under **Barcodes**.

On a count, unrecognized codes are kept with what was counted so you can name them later. See [Counting your inventory](/help/counting).

![The Scan page on a phone after a code that matched nothing: the scanner's strip says We don't recognize NOT-A-REAL-CODE with Create an item with this barcode, and the oil filter scanned before it is listed under Before that](scanning-unknown-phone "An unknown code")

## QR labels and phone cameras
Magpie's QR labels hold a short link ending in **/s/** and the label code. Any phone's camera app can open it: Magpie asks the person to sign in if they need to, then opens the item or place. The link only works for people in that organization, and a place only for people allowed there. Inside Magpie's own scanner the link is read as the label code, so it never leaves the organization you're in.

Barcode labels hold the label code itself, in Code 128, for hand scanners. See [Printing labels](/help/printing-labels).
