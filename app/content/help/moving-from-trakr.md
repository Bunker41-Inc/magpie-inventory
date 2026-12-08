---
title: "Moving from Trakr"
summary: "Bring your Trakr products, barcodes, count types and storage paths across, then count to get your quantities."
chapter: start
position: 6
learn:
  - How to bring a Trakr product export into Magpie.
  - How Trakr's columns are matched, including count types and storage paths.
  - How to bring several Trakr locations across.
  - How to get your quantities in, since Trakr's export doesn't include them.
keywords: [trakr, trakrsuite, migrate, migration, switch, switching, move, export, product catalog, count type, storage path, storage paths, msl, msl1, uom, is asset]
audience: managers
---
A Trakr product export imports as it is: Magpie recognizes its columns, turns count types into packs and storage paths into places, and adds every barcode. This guide covers what's particular to Trakr; [Importing from a spreadsheet](/help/importing) covers every option.

## Export from Trakr
In Trakr, export your products to Excel from the product catalog. If you use several Trakr locations and have an export for each, see [Several Trakr locations](/help/moving-from-trakr#several-trakr-locations) below.

## Upload the file
1. In Magpie, go to **Settings › Import** and tap **Import a file**.
2. Choose the Trakr file and tap **Upload and continue**.

When Magpie recognizes a Trakr export, the page says *looks like a Trakr export* under the file name, and the import is marked **Trakr** in the list of imports.

## Check how the columns are matched
These Trakr columns are matched for you:

| Trakr column | Magpie field |
|---|---|
| SKU | **SKU** |
| Name | **Name** |
| Description | **Description** |
| Barcodes | **Barcodes (several, comma-separated)** |
| UOM | **Unit** |
| Cost Price | **Cost** |
| Retail Price | **Selling price** |
| Category | **Category (path)** |
| Tags | **Tags** |
| Brand | **Vendor** |
| Count Type | **Pack name (e.g. Case)** |
| Count Type Quantity | **Units per pack** |
| MSL1 | **Minimum quantity** |
| Storage Paths | **Location (path)** |
| Is Asset | **Is equipment (yes / no)** |

Columns such as *MSL2* and *Asset Number* stay on **Ignore**. Look over every match before you go on: Trakr doesn't publish its export format, so names can differ.

### Brand becomes the vendor
**Brand** is matched to **Vendor**, and each new brand is added to your vendors. If the brand isn't who you buy from, choose **Ignore** for it, and set vendors later. See [Vendors](/help/vendors).

### Count types become packs
A count type like *Case* with 12 becomes a pack on the item, so you can count and order by the case: count "3 cases" and Magpie records 36. A count type of *Each* with 1 is the item itself and is skipped. See [Units and packs](/help/units-and-packs).

### Every barcode is added
All the barcodes in one **Barcodes** cell are added to the item, so any of them scans.

### Storage paths become places
A storage path such as *Main Warehouse > Shelf 1* becomes the place *Main Warehouse › Shelf 1*. Places you already have are found by name, and the rest are created with a type guessed from the name. When a product sits in several storage paths, only the first one is used. Places are created even though the export has no quantities, so your storage structure comes across.

### Assets become tools or equipment
Rows with **Is Asset** set to *Yes* become tools or equipment rather than stocked items. See [Adding items](/help/adding-items).

### Minimums
**MSL1** becomes each item's minimum for every place. If the file is for one site, match it to **Minimum at this location** instead, and it's set for the place in that row's storage path. See [Reordering](/help/reordering).

## Several Trakr locations
Magpie keeps one item list for all your sites, with stock kept per place. To bring in an export for each Trakr location:

1. Import the first location's export as above, with **MSL1** matched to **Minimum at this location**.
2. Import the next location's export the same way, and tick **Update items that already exist**. Products with the same SKU are updated rather than added twice, and their storage paths for this location are created.
3. Repeat for each location.

Without **Update items that already exist**, products you've already imported are skipped, and so are their storage paths and minimums in the later files.

## Check and import
Tap **Check the file** and look at any rows under **Problems**. When it looks right, tap **Import**.

## Get your quantities in
Trakr's product export has no quantities, so items start with no stock. There are two ways to get it in:

- **Count.** Start a count, walk your storage areas and scan or type what's there. This is the quickest way to stock you can trust. See [Your first count](/help/getting-started).
- **Import quantities.** If you have quantities in another spreadsheet, import a file with **Name**, **SKU**, **Quantity** and **Location (path)** columns, and tick both **Update items that already exist** and **Set stock of existing items to the file's quantity**.

> Tip: Count types make counting quicker. On a count, open **Count in packs** on a line and enter full cases and loose units together.

## After you move
- **Invite your team.** Magpie roles can keep people to their own sites. See [Team and roles](/help/team-roles).
- **Label your storage areas** so counters can scan where they are. See [Printing labels](/help/printing-labels).
- **Add photos** on each item's page; they aren't part of an import.
