---
title: "Importing sales from your till"
summary: "Take what your till sold off stock by importing its items-sold report as sales, with a preview first."
chapter: ordering
position: 4
learn:
  - How to export an items-sold report from your till and import it as sales.
  - How the columns are matched, and how each row finds an item and a place.
  - What the preview shows, and what happens to stock when you take the sales off.
  - How to deal with rows that don't match and lines that can't be taken off.
keywords: [sales, sales import, sales or usage, usage, till, pos, point of sale, register, cash register, square, shopify, lightspeed, clover, sold, items sold, sales report, returns, refunds, deduct, depletion]
audience: managers
---
Your till knows what sold; Magpie knows what's on the shelf. Import the till's items-sold report for a day or a week as **Sales or usage**, check the preview, and Magpie takes what sold off stock, so your counts and reorder suggestions start from the right numbers. A spreadsheet of what was used, such as back-bar products, works the same way.

## Before you start
Importing sales needs a role that can both import data and change stock. With the built-in roles, that's owners, admins and managers. You'll find it in **Settings › Import**: choose **Import sales**, or **Import a file** and then **Sales or usage**. Businesses that don't sell over a counter, such as trades, don't see the choice.

Give your items the same SKUs or barcodes as the items in your till. That's the surest way for every row to match. See [Adding items](/help/adding-items).

## Export the report from your till
Most tills have a report of items sold over a period: Square, Shopify, Lightspeed and Clover all do. Export it as a CSV or Excel (.xlsx) file for the days you want to take off stock. Comma, semicolon and tab-separated files all work, up to 50,000 rows and 20 MB.

The file needs:

- **An item column.** A SKU, a barcode or the item's name.
- **A quantity column.** How many sold or were used.

It can also have:

- **A variation column**, such as Variation, Variant or Variant title. It's used with the name to tell sizes and colours apart.
- **A place column**, such as Location, Store, Outlet or Shop, when one file covers several stores.
- **A date column.** The preview says which days the file covers.

Other columns can be left out.

## Upload the file
1. Go to **Settings › Import** and choose **Import sales**. Or choose **Import a file** and pick **Sales or usage** under **What's in the file?**
2. Choose the file and choose **Upload and continue**.

Nothing changes yet.

## Match the columns
Under **Match your columns**, each column of your file is listed with a few sample values and the field Magpie guessed for it:

| Field | Headings it recognizes |
|---|---|
| **SKU** | SKU, Variant SKU, Item SKU, Product SKU, Item code, Product code |
| **Barcode** | Barcode, UPC, EAN, GTIN, Variant barcode |
| **Item name** | Item, Item name, Product, Product name, Product title, Title, Name, Description |
| **Variation (size, colour)** | Variation, Variant, Variant title, Product variant title, Option |
| **Quantity sold or used** | Quantity, Qty, Qty sold, Units sold, Items sold, Net quantity, Net items sold, Sold, Used |
| **Location (where it sold)** | Location, Store, Outlet, Shop, Register location |
| **Date** | Date, Day, Sale date, Transaction date, Order date |

Capitals don't matter in headings, and underscores count as spaces. Change any guess, and choose **Ignore** for columns you don't need. **Quantity sold or used** is required, with at least one of **SKU**, **Barcode** or **Item name**.

In **Sold at**, choose the place these sales came from. It's used for every row that doesn't name its own place. Only places where you can change stock are listed. Choose **Use the file's Location column** if every row has one.

Choose **Check the file**. If the quantity or item column isn't matched, Magpie says so.

![The columns of a till's report matched to Item name, Variation, SKU and Quantity sold or used, with Sold at below](sales-import-new "Settings › Import › a sales import")

### How rows are matched
For each row, Magpie looks for the item in this order:

1. The SKU, ignoring capitals.
2. The barcode. A 12-digit UPC-A and the same code as a 13-digit EAN-13 count as the same barcode.
3. The exact name. With a variation, it first tries the name and variation together, so "Classic tee" with "M / Black" finds the item "Classic tee – M / Black". Variations called "Regular" or "Default Title" are ignored.

Archived items aren't matched. A place column is matched to a place by its name, or by its full path as Magpie shows it.

Rows for the same item and place are added together. Rows with no quantity, or zero, are skipped. A negative quantity is a return, and so is a number in brackets, as accounting exports show it: (2) means 2 came back.

## Check the preview
The preview shows **Items matched**, **Units sold or used (net)** and **Rows not matched** at the top. With a date column, it says which days the file covers. Stock still comes off when you take it off, not on those days.

Below is a line for each item and place, with **Where**, **Sold or used** (or "returned" and the amount), and **On hand now**.

When there isn't enough on hand to take off, **On hand now** says **not enough: count it first**. Unless your organization allows negative stock, that line won't go through. Counting the item first gets the number right; see [Counting your inventory](/help/counting).

**Not matched** lists each row that couldn't be used, with its row number, what was in the file, how many, and why:

- **No item matches**: no SKU, barcode or name matched. Gift cards and services often land here, which is fine.
- **No place called** a name: the file's place column names a place Magpie doesn't have, or one you don't have access to.
- **Choose where these were sold**: the row has no place, and you didn't choose one in **Sold at**.

Rows that didn't match are left out when you take the sales off stock. **Download rows with problems** gives you a CSV of them with the reason for each. If nothing in the file matched, the preview says so and there's nothing to take off.

You can change a column or **Sold at** and choose **Check again** as often as you like.

![A sales import preview with two matched items, one marked not enough, and one row not matched](sales-import-preview "Settings › Import › a sales import › preview")

> Tip: Fix the matches before you take anything off. Give the items the till's SKUs or barcodes, then choose **Check again**, or upload the same file again. A preview never changes stock.

## Take the sales off stock
Choose **Take off stock** and confirm. It runs in the background: you can leave the page, and you'll get a notification when it's done. For each item and place, Magpie records one stock change:

- What sold comes off as **Used or sold**.
- When an item's returns outnumber its sales, the difference goes back in as **Returned**.
- Each change has the note "Sales:" and the file name, so you can find it in [Activity](/help/activity).

These go through the same checks as any stock change:

- **Approvals.** If stock changes need approval and you can't approve them, the line waits for an approver. See [Approving stock changes](/help/approving-stock-changes).
- **Lots.** For items tracked by lot, sales come off the lot at that place that expires first.
- **Not going below zero.** Unless your organization allows negative stock, a line can't take off more than is there.

Items with serial numbers aren't changed by a sales import, because Magpie needs to know which unit sold. Update those on the item's page. See [Lots and serial numbers](/help/lots-and-serials).

Sales taken off this way count as usage, so they show in the **Stock usage and inactive inventory** report, and **What to reorder** works from what's really on the shelf. See [Using stock](/help/using-stock) for other ways stock is used.

## Retry lines that didn't go through
When it's done, the page says **Sales taken off stock**, or how many lines didn't go through, and the last column becomes **Result**: **Done**, **Waiting for approval**, or the reason a line didn't go through, such as not enough on hand or no lot of it at that place.

Not enough on hand usually means the item needs counting. Fix that, then choose **Try again**. Only the lines that didn't go through are tried again; lines that are done are never taken off twice.

## Upload the same file again
Magpie recognizes a file it has seen before. When the same file is imported again after an import of it was taken off stock, the preview says *You've uploaded this file before*, and lines that went off stock then show **Already taken off**, with a link to that import. Only the rest are taken off now, so you can fix the rows that didn't match and upload the same file again without counting any sale twice. If everything that matches was already taken off, the preview says so and there's nothing to press.

A different file is a different set of sales, even if it covers the same days. Export each day or week once.

## Past imports
Sales imports are listed with your other imports on **Settings › Import**, marked **Sales or usage**, with the file name, who uploaded it, when, how many rows and the status: **Uploaded**, **Validated** (checked, not taken off yet), **Importing**, **Completed** or **Failed**. Open one to see its preview or results.
