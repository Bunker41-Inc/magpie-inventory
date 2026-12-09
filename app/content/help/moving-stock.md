---
title: "Moving stock between locations"
summary: "Move some or all of an item from one place to another, with lots and serial numbers, in one recorded step."
chapter: stock
position: 2
learn:
  - How to move stock from an item's page, a location's page, Home or a scan.
  - How to move a particular lot, or choose the serial numbers that are going.
  - What a move records, and why the item's total doesn't change.
  - What happens if you move stock while it's being counted.
  - What moves Magpie suggests for you, and where.
keywords: [move, transfer, relocate, stock transfer, put away, shelf, bin, van, truck, warehouse, between locations, between sites, move all, lot, serial number, transfer stock]
---
A move takes stock out of one place and puts it into another in a single step: from the storeroom to the shelf, from the shop to a van, from one store to another. Both places change together, so stock is never counted twice or lost in between, and the item's total stays the same.

If stock arrived or left your business, use **Update stock** instead (see [Adding, removing and correcting stock](/help/updating-stock)).

## Move stock from an item
1. Open the item and choose **Move** under the quantity.
2. **From**: the place it's leaving. Only places that have some of this item, and that you can move stock from, are listed, each with how many are there ("Shelf A · 36 ea"). It starts where you last took this item from if there's still some there, otherwise where most of it is. The full path shows under it when the place is inside another, such as an aisle's shelf.
3. **To**: where it's going. Any place you can move stock to, apart from the one it's leaving: the places that already have some first, then the places you used lately, then the rest. It starts where you last moved something to, such as the van you're restocking.
4. **Quantity**: how many. Type it or use − and +. The line under it shows how many are available at **From**; **Move all** fills in all of them. Ask for more than there is and *Only 4 ea here* shows before you save.
5. **Note**: optional, such as *Put away PO-000037*.
6. Choose **Move**.

You go on to choose the next item to move, with a message such as *Moved 2 ea of Gloves from Shop to Van 2.* **Change** at the top picks a different item before you move.

If the item has no stock anywhere you can move from, the screen says **Nothing to move**, with **Add stock** for people who can update stock.

![The Move stock screen on a phone, moving oil filters from a shelf to a field service truck, with From, To, the quantity, how many are available and Move all](stock-move-phone "Move stock")

### Who can move stock
The built-in Owner, Admin, Manager and Member roles can move stock, and so can the frontline role on crew screens. If someone's access is limited to certain locations, both places must be ones they can use. Moves don't wait for approval, even when your organization requires approval for other stock changes.

## Start from a place or a scan
- **A location's page**: **Move stock** above **What's here** asks which item, with that place already chosen as **From**.
- **Home**: the **Move stock** tile asks which item. Scan it with the scanner at the top (press **SCAN** to open the camera, then again to read the code), or search by name, SKU, part number or barcode.
- **Scanning**: on that screen, scanning an item opens its move; scanning a location's label chooses that place as **From** (the scanner's strip shows it), then asks for the item.
- **Crew screens**: the **Move stock** button opens the same screen (see [Crew screens for frontline staff](/help/crew-screens)).

## Lots and serial numbers
**Lots.** For an item kept in lots, a **Lot** list appears under **From** with the lots at that place, each with its expiry date and quantity. It starts at the lot that expires first. The lot keeps its number and expiry date at the new place, and **Move all** moves everything in that lot.

**Serial numbers.** For an item with serial numbers there's no quantity. Tick each serial number that's going, from the ones in stock at **From**. Each unit's location changes to **To**, and the message says how many units moved.

See [Lots, expiry dates and serial numbers](/help/lots-and-serials) for more on both.

## What gets recorded
A move is one entry in **Activity** with the type **Moved**. Open it to see both sides: the item leaving **From** with the reason **Moved out** and arriving at **To** with **Moved in**, the quantity at each place afterwards, who did it, when and the note. It also appears in the item's history and in the **Transfers** view of **Reports › Stock movements**. See [Activity and history](/help/activity).

Because nothing left the business, a move doesn't change the item's total, its value or what the usage report counts. It does change what's at each place, so minimums at either end update straight away.

Stock moved to a place that held none of it, and had never counted it, keeps the date it was last counted where it came from. Moving freshly counted stock to a new shelf doesn't make it look never counted on Home.

Moved the wrong thing, or to the wrong place? The message after the move offers **Undo** for 30 seconds, which moves it back (see [Undo a change](/help/updating-stock#undo-a-change)).

## Moves during a count
You can keep moving stock while a count is going on. If the item is being counted at the place it's leaving, the move screen says so and links to the count. When the count is finished, Magpie takes the move into account, so the count doesn't undo it. See [Counting your inventory](/help/counting).

## Moves Magpie suggests
You don't have to work out every move yourself:

- **Every site** and **Purchase orders › What to reorder** suggest moving spare stock to places that are below their minimum before you buy more. See [Every site at once](/help/every-site).
- **Restock my van** lists what a van is short of and moves it from the shop in a tap. See [Using stock on jobs and services](/help/using-stock#restock-a-van).

Each of those makes ordinary moves, recorded in Activity like the ones you make here.
