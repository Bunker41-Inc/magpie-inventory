---
title: "Finding and changing many items"
summary: "Search, browse, filter and sort your item list, then change or archive many items at once."
chapter: items
position: 2
learn:
  - What search looks at, from names to part numbers, custom fields, barcodes and serial numbers, and how it handles a misspelling.
  - How to browse by category and narrow the list with each filter and sort.
  - How to change the category, tags or minimum of many items at once, or archive them.
  - How to find archived items, your favourites and the search across everything.
keywords: [find, search, look up, lookup, misspelling, typo, did you mean, part number, oem, filter, sort, browse, category, folder, list view, grid view, low stock, out of stock, last counted, bulk edit, bulk update, bulk action, mass edit, select all, archive, archived, restore, saved view, bookmark, favourite, favorite]
---
The item list under **Items** is where you look things up and tidy your catalogue. Everyone who can sign in can search and filter it. Changing many items at once is for people who can edit items.

![The item list with category tiles across the top, the search box and filters, and a table of items](item-list "Items")

## Search the list
Type in **Search name, part number, barcode or serial**; on a computer, pressing **/** jumps to it. The list updates as you type. Search looks at:

- the name, SKU, vendor's part number, **Other part numbers**, custom field values, description and private notes, matching the start of each word you type
- the name, SKU and part numbers for what you typed anywhere in them, so *1355* finds *LF-11355*
- the item's label code, any of its barcodes and any of its serial numbers, which must match exactly

Typing *bolt 24* finds items with words starting *bolt* and *24*. Dashes and spaces in a part number don't matter: *lf11355*, *LF 11355* and *LF-11355* all find it. Barcodes, serial numbers and label codes have to be complete: part of a barcode won't find it.

If nothing matches what you typed, Magpie corrects a misspelt word to the nearest word your own items use and says so: *oil filtr* shows **Showing "oil filter" instead** with the oil filters. Numbers and codes are never changed.

On a computer, the scan button next to the search box opens the camera to look up a barcode. On a phone or tablet, use the round scan button in the middle of the tab bar. See [Scanning](/help/scanning).

Archived items aren't searched.

## Browse by category
Categories sit as tiles above the list, each with how many items it holds, the categories inside it included. At the top level, the first tile, **All items**, shows everything.

Click a category to open it. The categories beside it stay on screen with the open one outlined, so you can switch between them, and the categories inside it are listed under **Categories in** with its name. The list shows the items filed directly in that category. As soon as you search or filter, the results include everything in the categories inside it too.

People who can edit items see **New category** here, and a pencil to rename or move the open category. See [Locations, categories and tags](/help/locations-and-categories#categories).

## Filter the list
Click **Filter** to open the filters. Each one applies as soon as you choose it, and the button shows how many are on. **Clear all** turns them off. Filters work inside the open category, so open a category first to narrow the list to it.

| Filter | Choices |
|---|---|
| **Stock** | **In stock** (more than zero). **Healthy**: in stock with a minimum and not low. **Low stock**: in stock but at or below its minimum, or at or below a minimum for a place you can see. **Out of stock**: none left. **Low or out of stock**. **No minimum set**: in stock with no minimum anywhere. |
| **Last counted** | **In the last 7 days**, **8–30 days ago**, **31–90 days ago**, **Over 90 days ago** or **Never counted**. An item is as fresh as the least recently counted place it's stocked that you can see. |
| **Location** | Items with stock at that place or anywhere inside it. |
| **Tag** | Items with that tag. Clicking a tag on an item's page does the same. |
| **Type** | **Stocked item** or **Tool or equipment**. |

With a **Stock** filter on, the heading says what's showing, with **Show everything** to drop it. When you're looking at low or out-of-stock items, purchase orders are on and you can manage purchasing, **Order what's low** takes you to what to reorder (see [Reordering](/help/reordering)).

![The Filter panel open over the item list, with Only my favorites, Stock, Runs out, Last counted, Location, Tag and Type](item-list-filters "Items › Filter")

Home opens this list already filtered from each group under **Stock health** and the low-stock line under **Needs you**, and **Counts** does from each age under **Count freshness**.

> Tip: The search, filters, sort and open category are all part of the page's address. Bookmark a list you use often, or send the link to a teammate.

## Sort and switch views
**Sort** orders the list by **Name**, **Most stock**, **Least stock**, **Recently updated** or **Item number**.

The two buttons beside it switch between **List** and **Grid**. Magpie remembers your choice.

- **List** on a computer is a table: **Name**, **SKU**, **Category**, **Quantity**, **Min**, **Value** (for people who can see costs) and **Updated**. On a phone it's a row per item with its category and SKU.
- **Grid** shows a card per item with its photo, which helps when you know a thing by sight.

The list shows 50 items at a time. **Previous** and **Next** at the bottom move between pages.

## Change many items at once
On a computer or tablet, in **List** view, people who can edit items see a tick box at the start of each row. Tick the items you want, or tick the box in the heading to select every item on the page. A bar appears at the bottom with how many are selected:

- **Move to category…**: files them all in one category.
- **Set vendor…**: gives them all one vendor. It's there once you have a vendor in **Settings › Vendors** (see [Vendors](/help/vendors)).
- **Add tags**: adds tags, separated by commas, to the tags they already have.
- **Min qty**: sets the same **Minimum quantity** on each, the one for all places together.
- **Labels**: opens label printing for the selected items (see [Printing labels](/help/printing-labels)).
- **Archive**: archives them all, after you confirm.

Fill in one or more of the boxes and click **Apply**. Boxes you leave empty change nothing, so you can't use the bar to clear a category or vendor; do that on each item's **Edit** page.

![Three items ticked in the list and the bar at the bottom with Move to category, Set vendor, Add tags, Min qty, Apply, Labels and Archive](item-list-bulk "Changing several items at once")

A change applies to every selected item or to none. If one item can't be saved, for example because a required custom field is empty, nothing changes and Magpie names the item and the problem.

> Tip: To find everything without a minimum, filter **Stock** by **No minimum set**, select the page, type a number in **Min qty** and click **Apply**.

## Archived items
**Archived items** at the bottom of the list shows what's been archived, newest first, with when. People who can edit items can click **Restore** to put one back in the list. Archived items keep their history but don't appear in search, scans or new counts. See [Adding and editing items](/help/adding-items#archive-restore-or-delete).

## Favourites and recently viewed
Star an item on its page to keep it handy: **Filter › Only my favorites** lists your starred items, and **Search** shows them, with the last six items you opened, before you type. Each person has their own.

## Search everything
**Search** (in the sidebar on a computer, or under **More** on a phone) looks through items, places and categories at once, the same way as the item list. A complete barcode, label code, SKU or serial number shows **Exact match** at the top, with the item's name.

It says how many items match and lists the best 30: the name, SKU or code exactly as typed first, then names starting with it. Among matches that are equally good, the items you changed stock of in the last 30 days come first, the latest first. Each shows how much there is, and where most of it is among the places you can see, such as *39 in Aisle 01 › Shelf A · 1 more place*. When more match, **See all** opens them all in the item list with the same search.

If nothing matches, even with a misspelling corrected, **Did you mean** lists the items with the nearest names. People who can edit items also get a link to add what they typed as a new item.

The item search on **Use stock**, **Damaged or lost**, **Move stock**, **Update stock** and **Check out** works the same way.
