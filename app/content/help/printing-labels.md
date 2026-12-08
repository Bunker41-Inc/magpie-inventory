---
title: "Printing labels"
summary: "Print QR code or barcode labels for items, shelves, bins and vans, on Avery sheets or a label printer."
chapter: scanning
position: 2
learn:
  - How to print labels for one item, several items, or a place and the places inside it.
  - When to choose a QR code and when to choose a barcode.
  - Which Avery sheets and label printer sizes Magpie lays out, and how to finish a part-used sheet.
  - What's printed on each label, and how to print the PDF so it lines up.
keywords: [label, labels, print, printing, bluetooth, phomemo, m110, m120, m220, sticker, tag, asset tag, bin label, shelf label, location label, qr, qr code, barcode, code 128, avery, 5160, 5163, 22805, l7160, l7651, letter, a4, thermal, label printer, roll, zebra, dymo, brother, rollo, pdf]
---
Every item and place in Magpie has its own label code, shown as **Label code** on an item and **Location code** on a place. A label prints that code as a QR code or a barcode, with the name beside it, so anyone can scan a shelf, a bin or a tool to open it in Magpie.

Labels for items are printed by people whose role can **Create, edit, archive and label items, and organize categories** (owners, admins, managers and members), and labels for places by people whose role can **Create, edit and label locations** (owners, admins and managers). Everyone else can scan labels but doesn't see the buttons to print them.

## Choose what to label
- **One item**: open the item, open its **⋯** menu (**More actions**) and choose **Print label**.
- **Several items**: in the item list, tick the items, then choose **Labels** in the bar that appears. Ticking items needs permission to create and edit items.
- **A place**: open it from **Locations** and choose **Labels** (the printer button on a phone). You get a label for that place and one for each place directly inside it, which suits an aisle and its shelves or a room and its bins.

The **Print labels** screen lists everything you chose under **What to label**, with each label code.

![The Print labels screen for a place, listing an aisle and the six shelves inside it, each with its location code](labels-location "Labels for a place")

## Set the options
- **Code type**: **QR code** or **Barcode** (see below).
- **Label size**: an Avery sheet or a label printer size (see [Label sizes](/help/printing-labels#label-sizes)). Magpie remembers the size you last printed on, and starts there next time.
- **How many per item**: **A set number**, with how many in **Copies** (1 to 100), or **One per unit in stock**, which prints one for each unit on hand (at least 1, at most 200 per item). Use one per unit for tools or equipment that each need a tag.
- **Also show**: one more detail on item labels: **SKU**, **Price**, **Main location** (the place holding the most of the item), **Category**, or **Nothing else**.
- **Start at label #**: where on the first sheet to start (see [Finish a part-used sheet](/help/printing-labels#finish-a-part-used-sheet)).

The **Preview** beside the form shows how a label will look, and switches when you change the code type. **How many per item**, **Copies** and **Also show** only appear when you're printing items.

When it looks right, choose **Create printable PDF**.

![The Print labels screen with three items listed, the QR code and Barcode choices, the label size, copies and a preview](labels-new "Print labels")

## QR code or barcode
**QR code** holds a short link to the item or place. Any phone's camera app can open it, and Magpie's own scanner reads it too. The link only opens for people in your organization, after they sign in, and a place only for people allowed there.

**Barcode** prints the label code itself as a Code 128 barcode. Choose it for handheld laser scanners.

Both work with Magpie's camera scanner. If most people scan with phones, choose QR codes; if your team uses hand scanners, choose barcodes.

> Note: Labels carry Magpie's label code, not the manufacturer's barcode. Products that already have a UPC or EAN can be scanned as they are once that barcode is added to the item. See [Scanning barcodes and QR codes](/help/scanning).

![The label preview showing a Code 128 barcode with the item's name and label code below it](labels-barcode-preview "Barcode label preview")

## Label sizes
Choose the size that matches your labels. Sheet sizes print a full page of labels; label printer sizes print one label per page, for printers that print from a roll.

| Label size | Labels |
|---|---|
| Address labels · 1" × 2⅝" (Avery 5160) | 30 per Letter sheet |
| Shipping labels · 2" × 4" (Avery 5163) | 10 per Letter sheet |
| Square labels · 1.5" × 1.5" (Avery 22805) | 24 per Letter sheet |
| Labels · 63.5 × 38.1 mm (Avery L7160) | 21 per A4 sheet |
| Mini labels · 38.1 × 21.2 mm (Avery L7651) | 65 per A4 sheet |
| Label printer · 2" × 1" | 1 per page |
| Label printer · 2.25" × 1.25" | 1 per page |
| Label printer · 4" × 6" | 1 per page |
| Label printer · 57 × 32 mm | 1 per page |
| Label printer · 40 × 30 mm | 1 per page |
| Label printer · 50 × 30 mm | 1 per page |

Other sheets with the same layout as one of these Avery sheets print the same way.

## Finish a part-used sheet
Labels are numbered across each row, left to right, then down the sheet. If the first five labels on a sheet of Avery 5160 are gone, set **Start at label #** to 6: the first label prints in the sixth spot, the rest follow, and new sheets start at the top. It only matters for sheets.

## What's on a label
With a QR code, the code is on the left and the words on the right. With a barcode, the barcode runs across the top and the words are centred below it. Long names shrink to fit.

- **Items**: the name in bold, the label code, the SKU when there is one, and your **Also show** choice.
- **Places**: the name in bold, the label code, the places it's inside (for example, "Warehouse › Aisle 1"), and what kind of place it is, such as Shelf, Bin or Vehicle.

A label code never changes, so you can reprint a worn or lost label at any time and old copies still work.

## Print the PDF
**Create printable PDF** opens the labels as a PDF in your browser, ready to print or save. You can print up to 1,500 labels at a time; for more, print in batches.

In the print dialog, print at **100%** or **Actual size** and turn off **Fit to page** or any scaling, or the labels won't line up with the sheet. For a label printer, choose the paper size that matches your labels in the printer's settings.

> Tip: Print the first page on plain paper and hold it against a sheet of labels before you use the real thing.

In the iPhone and iPad app, **Create printable PDF** opens the labels in the phone's own viewer, with **Print** and **Share** at the bottom; **Done** brings you back.

## Print on a Bluetooth label printer
In the iPhone and iPad app you can print straight to a **Phomemo M110** (or M120 or M220) over Bluetooth, without a PDF.

1. Turn the printer on and load a roll of labels with gaps between them.
2. Choose what to label. On a phone, **Items › Select** shows a tick box on each item; tick them, then **Labels**.
3. Choose the **Label size** that matches the roll, such as **Label printer · 40 × 30 mm**.
4. Tap **Print on Bluetooth printer**. The first time, allow Bluetooth, then pick your printer from the list. Magpie remembers it.

The labels print one after another, with the same QR code or barcode, name and code as the PDF. **Use a different printer** picks again next time. If nothing prints, check the printer is on and near the phone, and that Bluetooth is allowed in **Settings › Magpie**.

In a browser, use **Create printable PDF** and print from the printer's own app.

Once your labels are up, scanning a place's label opens it with what's stored there, and on a count it switches where you're counting. See [Scanning barcodes and QR codes](/help/scanning) and [Locations, categories and tags](/help/locations-and-categories).
