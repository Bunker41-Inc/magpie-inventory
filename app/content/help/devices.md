---
title: "Phones, tablets and computers"
summary: "Use Magpie in the browser on any device or in the iPhone and Android apps, add it to your home screen, scan with a hand-held scanner, and choose light or dark."
chapter: start
position: 7
learn:
  - How Magpie works in a browser on phones, tablets and computers.
  - How to add Magpie to your home screen so it opens like an app.
  - How hand-held barcode scanners work with Magpie.
  - How to choose light or dark, and what Magpie does for accessibility.
keywords: [device, devices, phone, iphone, android, ipad, tablet, computer, laptop, desktop, browser, app, download, app store, google play, install, home screen, pwa, hand scanner, bluetooth scanner, usb scanner, keyboard wedge, dark mode, light mode, theme, appearance, accessibility, screen reader, keyboard]
---
Magpie runs in the web browser, so the same account works on a phone in the stockroom, a tablet on the receiving bench and a computer in the office. There's nothing you have to install, and there are apps for iPhone, iPad and Android if you'd like one.

## Use Magpie in a browser
Open your Magpie address in any up-to-date browser and sign in with your email and password. You see the same organizations and the same stock on every device, and a change made on one shows up on the others. On a count, several people's progress updates live.

The layout follows the size of the screen:

- On a computer or a large tablet, the menu is a sidebar down the left.
- On a phone or a smaller tablet, a tab bar sits at the bottom with **Home**, **Items**, **Scan**, **Counts** and **More**, and **More** holds everything else.

See [How Magpie works](/help/overview#find-your-way-around) for what's where.

![The sidebar on a computer: the organization's name, Search, then Home, Counts, Items, Locations and the rest of the menu, with Notifications, Settings, Help and your name at the bottom](devices-sidebar "The sidebar")

### Staying signed in
When you sign in, tick **Keep me signed in on this device** on a device only you use. Without it, Magpie signs you out after 12 hours without activity. Every device you're signed in on is listed in **Your account › Password & signed-in devices**, where you can sign any of them out. See [Security](/help/security).

On a shared device, leave the box unticked and sign out when you're done: **Your account › Sign out**.

### Using the camera
Any phone or tablet camera scans barcodes and QR codes in the browser. The first time, the browser asks for permission to use the camera. Scanning also needs a secure (https) connection, which your Magpie address has. See [Scanning barcodes](/help/scanning), and [The camera won't scan](/help/troubleshooting-camera) if it doesn't start.

## Add Magpie to your home screen
You can add Magpie to a phone's or tablet's home screen, and install it on a computer whose browser supports it. It then opens in its own window without the browser's address bar and, once you're signed in, goes straight to your last organization's Home, like an app.

- **iPhone and iPad (Safari):** tap the Share button, then **Add to Home Screen**.
- **Android (Chrome):** open the browser menu, then **Add to Home screen** or **Install app**.
- **Computer (Chrome or Edge):** use the install button in the address bar, or **Install** in the browser menu.

On Android and on a computer, touch and hold the Magpie icon (or right-click it) for a **Scan** shortcut that opens the **Scan** page in your last organization, its camera on. iPhone and iPad don't offer shortcuts for home-screen web apps.

The exact words depend on the browser and its version. Everything works the same as in the browser, including the camera and counting without a connection. See [Counting without a connection](/help/counting-offline).

## Apps for iPhone and Android
On an iPhone or iPad, get **Magpie** from the [App Store](https://apps.apple.com/app/id6742420624). On an Android phone or tablet, get it from [Google Play](https://play.google.com/store/apps/details?id=ca.bunker41.magpie). Sign in as you would in the browser. The apps have the same screens, with the phone's scanner and changes kept on the phone until there's a connection. The apps from the stores sign in to the hosted service at magpieinventory.com. With Magpie on your own server, use the browser and add it to your home screen.

## Hand-held barcode scanners
USB and Bluetooth barcode scanners that type what they scan, like a keyboard, should work with Magpie. A generic Bluetooth scanner has been checked, in a web browser and in the iPhone and Android apps; USB scanners and other models haven't been checked yet, so test yours first under **Hand scanner** in **Your account**. There's usually nothing to set up in Magpie. The scanner should finish each code with Enter or Tab, which most do out of the box. Connect a Bluetooth scanner to the phone, tablet or computer the way you'd connect a keyboard.

What a scan does depends on where you are:

- If the cursor is in a box, such as **Search**, an item's barcode field or **Type a code**, the scanner types the code into it.
- On a counting screen, a scan counts. Where a screen asks for an item, such as **Update stock** or **Log waste**, it chooses the item. When receiving an order, it adds a serial number.
- On the **Scan** page, it shows what the code is under the scanner, as **SCAN** does.
- Anywhere else, Magpie looks the code up and opens the item or place it belongs to. If nothing has that code, the **Scan** page opens and says so, and people who can add items get **Create an item with this barcode**.

Every trigger pull counts, even the same code twice in a row, so scanning five identical boxes counts five. With the cursor in a number box, such as a count line's quantity, the scan counts the item and the box keeps its number. A code needs at least four characters to be picked up when the cursor isn't in a text box. To check a scanner, or change what it ends codes with, how fast it types, or a prefix or suffix it adds, use **Hand scanner** in **Your account**. See [Scanning barcodes](/help/scanning).

## Light and dark
Magpie comes in a light and a dark theme. Choose in **Your account** under **Appearance**:

- **Automatic** follows your device's setting, switching when it does.
- **Light** or **Dark** stays that way.

The choice is saved to your account, so it follows you to every device you sign in on. **Your account** is your name at the bottom of the sidebar, or the last entry under **More** on a phone.

![Your account: Profile with photo, name, email and time zone, then Appearance with Automatic, Light and Dark, then Password & signed-in devices, Your organizations and Sign out](devices-account "Your account")

## Accessibility
Magpie is built to meet WCAG 2.2 level AA, and every screen is checked automatically on each change, in light and dark, down to a phone 320 pixels wide.

- **Keyboard:** the first link on every page is **Skip to content**. On a computer, **/** jumps to Search, and Escape closes dialogs and sheets. After each page change, focus moves to the page's content.
- **Screen readers:** a new page's title is announced, and so are messages like "Saved". Error messages stay until you close them, and a form that comes back with errors moves focus to the list of what to fix.
- **No camera needed:** next to every scanner you can type the code or search for the item, and when the camera can't start, **Scan from a photo** reads a code from a picture instead.
- **More than colour:** states like low or out of stock are written in words as well as shown in colour.
- **Zoom and touch:** pages reflow when you zoom in, and buttons are large enough to tap on touch screens. Animations are reduced when your device asks for less motion.

PDFs, such as labels, count sheets and purchase orders, aren't tagged for screen readers. For the data in them, use the CSV or Excel downloads.

> Tip: If something in Magpie is hard to use with your setup, tell us through **Send feedback** in the menu.
