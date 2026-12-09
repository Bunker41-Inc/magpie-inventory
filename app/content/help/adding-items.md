---
title: "Adding and editing items"
summary: "Add items with their starting stock, photos and barcodes, fill in the details you need, and archive what you no longer use."
chapter: items
position: 1
learn:
  - How to add an item with its starting stock, barcode and photos in one step.
  - What each field under More details is for, from SKU and part numbers to cost, price and minimums.
  - What the item page shows, and where to find an item's full history.
  - How to star, duplicate, archive, restore or delete an item.
keywords: [item, add item, new item, create, edit, already have, duplicate warning, same name, product, part, photo, picture, file, attachment, manual, barcode, upc, ean, sku, part number, oem, label code, cost, price, value, minimum, reorder point, par level, favourite, favorite, star, duplicate, copy, archive, restore, delete, history]
---
An item is anything you keep track of: a part, a tool, a product or a supply. It has one record, however many places hold its stock.

Owners, admins, managers and members can add and edit items. Crew and viewers can't. To let someone else, give them a role with **Create, edit, archive and label items, and organize categories** (see [Team and roles](/help/team-roles)).

## Add an item
Go to **Items** and click **Add item**. Only **Name** is required. Everything else can wait.

### The basics
The top of the form covers what most people need on day one:

- **Quantity** and **Location**: how many you have now and where. Magpie suggests the place you last added an item to, or your main place. The stock is recorded as *Starting stock*.
- **Comes in cases, boxes or packs?**: give the pack a name and **How many in one**, like *Case* and *12*. Tick **The quantity above is in these packs** and 4 cases of 12 is kept as 48. See [Units and packs](/help/units-and-packs).
- **Barcode**: scan it with the camera button or type it. You can add more barcodes later.
- **Photo**: **Add photos** takes one or several pictures.

### Already have it?
As you fill in the form, Magpie checks your items. If one already has the same name (whatever the capitals, spaces and punctuation), SKU, barcode or part number, a note under **Name** says so, with how much there is and where, such as *Already have Oil filter, bypass spin-on (LF-11355) · 39 ea in Aisle 01 › Shelf A — open it?* Click **open it** to go to that item instead. The note doesn't stop you: if it really is a different item, carry on and click **Add item**.

Click **Add item** to save. If your stock changes need approval, the item is created straight away and its starting stock waits for approval (see [Approving stock changes](/help/approving-stock-changes)).

> Note: For an item tracked by serial number, the quantity on this form isn't used. Add the units afterwards on **Update stock**, one serial number each. A lot-tracked item's starting stock goes into a lot named *Initial*. See [Lots, expiry dates and serial numbers](/help/lots-and-serials).

If something comes in sizes or colours, click **Comes in sizes or colours? Add them all at once** above the form instead. See [Sizes and colours](/help/sizes-and-colours).

![The Add item form with More details open, showing Type, Counted in, SKU, Category and Tags](item-add-form "Items › Add item")

### More details
Open **More details** for everything else. When you edit an item, this section is already open.

| Field | What it's for |
|---|---|
| **Type** | **Stocked item** or **Tool or equipment**. It sets the icon shown when there's no photo, and you can filter the item list by it. Nothing else depends on it: any item can be checked out. |
| **Counted in** | The unit you count in: each, kilograms, metres. It can't be changed once stock has been recorded. See [Units and packs](/help/units-and-packs). |
| **SKU** | Your own code for the item. Each SKU can be used by only one item, and scanning or searching for it finds the item. |
| **Category** | Where it's filed in your item list, for browsing, counts and reports. Categories can sit inside other categories. One per item. |
| **Tags** | Extra labels to filter the list and reports by, separated by commas. An item can have several. |
| **Minimum quantity** | Also called a reorder point or par level. When total stock across all places drops to this level, the item is low. Each place can also have its own minimum, under **Minimum by location** on the item page. See [Reordering](/help/reordering). |
| **Usually reorder** | How many you normally order at once. Without it, suggested orders only top up to the minimum. |
| **Cost per unit** | What one unit costs you. |
| **Selling price** | Only if you sell it. Leave it empty otherwise. |
| **Vendor** | Who you usually buy it from. |
| **Vendor's part number** | The vendor's code for it. Search finds it. |
| **Other part numbers** | OEM, aftermarket or old numbers, separated by commas. Search finds the item by any of them. Up to 20. |
| **Description** | What it is, in your words. |
| **Private notes** | Notes for your team, shown in a shaded box on the item page. |
| **Custom fields** | Fields your organization added. See [Custom fields](/help/custom-fields). |
| **Tracking** | **Track serial numbers** or **Track lots and expiry dates**, when those features are on. |

People who can manage purchasing also see **Or type a new vendor's name** under **Vendor**: type a name and the vendor is added when you save.

Categories and tags each do a different job. [Locations, categories and tags](/help/locations-and-categories) explains when to use each.

### Cost, price and value
**Cost per unit**, the item's **Total value** and the inventory value on Home are shown only to people whose role can **See costs and inventory value**: owners, admins and managers by default. Everyone who can see the item sees the **Selling price**.

When you receive a purchase order line that has a unit cost, the item's cost changes to that latest price per unit. Each stock change keeps the cost it happened at, so a new price doesn't rewrite the past. See [Purchase orders](/help/purchase-orders).

## Barcodes and codes
Every item gets two codes of its own when it's created:

- **Item #**, a running number. You can sort the item list by it.
- A **Label code**, printed on labels you make in Magpie. Scanning it opens the item. See [Printing labels](/help/printing-labels).

An item can have any number of barcodes: the manufacturer's UPC and your own label, or old and new packaging. In the **Barcodes** box on the item page, scan or type one in **Add a barcode** and click **Add**. Click the **×** next to one to remove it.

A barcode can belong to only one item. Magpie matches a UPC with its EAN-13 form, so either scan finds the item.

If the item has packs, **The next barcode is on:** lets you say the barcode is printed on a pack. Scanning that barcode in a count then counts the whole pack. See [Units and packs](/help/units-and-packs#pack-barcodes).

Scanning finds an item by its label code, any of its barcodes, one of its serial numbers or its SKU. See [Scanning](/help/scanning).

## Photos and files
Once an item is added, its photos and files are managed on its page. The **Edit** form never replaces them.

- **Photos**: under the main photo, click **Add a photo** (**Add photo** once there's one, **Photo** on a phone). PNG, JPEG, WebP, GIF or HEIC, each under 10 MB, up to 10 per item. The first photo is the one shown in lists.
- **Files**: in the **Files** box, click **Attach file** for manuals, spec sheets or warranty cards. PDF, text, CSV, image, Word or Excel files, each under 25 MB.

Click the bin icon on a photo or file to remove it. Removing one can't be undone.

## The item page
Open any item to see everything about it. Across the top are the star, **Edit**, and the **More actions** menu with **Full history**, **Print label** and **Count this item**, plus **Duplicate** and **Archive** for people who can edit items.

![An item page showing stock on hand with its pack breakdown, where it is, how fast it's used, details, barcodes and packs](item-page "An item's page")

The main column shows:

- **On hand**: the total, a **Low stock** or **Out of stock** badge, the total in its largest pack (*= 7 bags of 25 + 17 ea*), cost and value, and the minimum. **Update stock** and **Move** are here for people who can change stock.
- **Waiting for approval**: stock changes for this item that aren't in the numbers yet.
- The item's other sizes and colours, if it's part of a product, with **See the grid**.
- **Where it is**: each place that holds it, with the lot for lot-tracked items. The pencil updates stock at that place.
- **Minimum by location**, when you have more than one place.
- **Serial numbers** or **Lots**, for tracked items, each with **Manage**.
- **History**: the last 10 stock changes.

The side column shows **Details** (only the fields that have a value), **Barcodes**, **Packs** and **Files**.

## History
The **History** box lists recent stock changes: what happened, where, the lot or serial number, who, when and any note, with the change and what's left there. Click one to open the full record in Activity.

**More actions › Full history** shows every stock change in pages, and beside it **Edits**: the last 50 changes to the item itself, who made them and each field's old and new value. Photos, files, barcodes and packs added or removed, and archiving, are listed there too. See [Activity](/help/activity) for every change across your organization.

## Star your favourites
Click the star next to an item's name to add it to your favourites. **Items › Filter › Only my favorites** lists your starred items, and **Search** shows them, with the items you opened lately, before you type. Stars are yours alone; they don't change anything for your team.

## Edit an item
Click **Edit**, change what you need and click **Save changes**. **Counted in** and the tracking settings are locked once stock has been recorded, because past quantities would no longer make sense. Each saved change is listed under **Edits** in the item's full history.

## Duplicate an item
**More actions › Duplicate** opens a filled-in **Add item** form, named *(copy)*, with the original's details: type, unit, category, tags, minimum and usual reorder amount, cost, price, vendor, part numbers, description, notes, custom fields and tracking settings. It doesn't copy the SKU, barcodes, photos, files, packs, stock, lots or serial numbers. Change the name, add a quantity and location if you like, and click **Add item**.

## Archive, restore or delete
**More actions › Archive** hides an item you no longer use. It disappears from the item list, search and scans and is left out of new counts. Its stock and history are kept, and the item page says when it was archived.

To bring one back, open **Archived items** at the bottom of the item list and click **Restore**, or choose **More actions › Restore** on the item's page.

An item that has never had stock can be deleted: click **Edit**, then **Delete this item** at the bottom. Once an item has stock history it can only be archived, so its history stays complete.

> Tip: To archive many items at once, tick them in the item list and click **Archive**. See [Finding and changing many items](/help/finding-items).
