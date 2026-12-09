---
title: "Moving from Sortly"
summary: "Bring your Sortly items, folders, barcodes and quantities across, and check the totals before anything is added."
chapter: start
position: 5
learn:
  - How to bring a Sortly export into Magpie.
  - How Sortly's columns are matched, and which ones to check.
  - Why Sortly folders become places, and how to make them categories if yours aren't places.
  - What to do once your items are across.
keywords: [sortly, migrate, migration, switch, switching, move, export, folders, subfolders, sid, entry name, min level, barcode/qr]
audience: managers
---
A Sortly export imports as it is: Magpie recognizes its columns, turns its folders into places and keeps your quantities. You see every match and a preview with totals before anything is added. This guide covers what's particular to Sortly; [Importing from a spreadsheet](/help/importing) covers every option.

## Export from Sortly
In Sortly, export your items to a CSV or Excel file. Sortly's own help explains where the export is. One export with all your folders is easiest, because Magpie builds your places from the folder columns.

## Upload the file
1. In Magpie, go to **Settings › Import** and tap **Import a file**.
2. Choose the Sortly file and tap **Upload and continue**.

When Magpie recognizes a Sortly export, the page says *looks like a Sortly export* under the file name, and the import is marked **Sortly** in the list of imports.

## Check how the columns are matched
These Sortly columns are matched for you:

| Sortly column | Magpie field |
|---|---|
| Entry Name | **Name** |
| Sortly ID (SID) | **SKU** |
| Quantity | **Quantity** |
| Unit | **Unit** |
| Min Level | **Minimum quantity** |
| Price | **Selling price** |
| Notes | **Notes** |
| Tags | **Tags** |
| Barcode/QR1-Data | **Barcode** |
| Barcode/QR2-Data | **Second barcode** |
| Primary Folder | **Location (path)** |
| Subfolder-level1, Subfolder-level2… | **Sub-location level 1**, **2**… |
| Entry Type | **Row type (Item / Folder)** |

Sortly doesn't publish its export format, so its column names can differ from these. Always look over the matches, and choose the right field for any column left on **Ignore**. Columns for your own Sortly fields can fill Magpie custom fields: add the fields in **Settings › Custom fields** first, and they appear in the list as **Custom field:** followed by the name. See [Custom fields](/help/custom-fields).

### Price: selling price or cost?
Sortly's **Price** is matched to **Selling price**. If you used it for what you paid, change it to **Cost**. Cost is what the preview's **Total value in file** and Magpie's inventory value are worked out from, so leaving it as a selling price shows a value of zero.

### Units
Sortly's unit names are matched to your units of measure by name or abbreviation, and common ways of writing one are understood: Sortly's *units* is **Each**, and so are *pcs* and *ea*. A unit that's still unknown is added as a new one, listed under **New units** in the preview before anything is added. If your Sortly units don't mean anything beyond "one of these", choose **Ignore** for that column; items without a unit are counted in whole numbers. See [Units and packs in the file](/help/importing#units-and-packs-in-the-file).

### Minimums
**Min Level** becomes each item's minimum for every place. If the minimum really belongs to one place, match it to **Minimum at this location** instead, and it's set for the place on that row. See [Reordering](/help/reordering).

## How folders become places
Sortly uses folders for where things are, so Magpie makes them places. **Primary Folder** is the top place, and each sub-folder level is a place inside the one before: a row in *Shop* and *Shelf A* lands in *Shop › Shelf A*. Places you already have are found by name; the rest are created, with a type guessed from the name. Rows marked *Folder* in an **Entry Type** column create their place even when there's nothing in it.

If you used Sortly folders to group things rather than for places, match **Primary Folder** to **Category (path)** instead and the sub-folder columns to **Ignore**. Your folders become categories. Then choose a place under **Put quantities in** for the stock. See [Locations, categories and tags](/help/locations-and-categories) for the difference.

## The same item in several folders
Rows that share a Sortly ID (or a name, when there's no ID) become one item, with stock in each place. A drill with 3 in *Shop › Shelf A* and 1 in *Truck 1* becomes one drill with 4 on hand: the preview marks the second row **Add stock**.

If your export gives the same item a different ID in each folder, match **Sortly ID (SID)** to **Ignore** so rows are matched by name instead.

## Check the totals and import
Tap **Check the file**. Compare **New items** and **Stock to add** with what Sortly shows, and look at any rows under **Problems** or **Rows skipped**. When it matches, tap **Import**. The finished import shows **Stock: preview → added** side by side, and says why if they differ.

> Tip: Rows with problems are left out. **Download rows left out**, fix them in the spreadsheet and import that file afterwards.

## After you move
- **Count to confirm.** A count shows whether the shelves match what came across. See [Your first count](/help/getting-started).
- **Labels keep working.** Barcodes and QR codes in the export are added to the items, so labels carrying those same codes scan in Magpie. Print new ones for anything without a code. See [Printing labels](/help/printing-labels).
- **Add photos.** Photos aren't part of an import; add them on each item's page.
- **Invite your team** and give each person a role. See [Team and roles](/help/team-roles).
