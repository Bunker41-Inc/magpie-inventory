---
title: "Pick lists"
summary: "List what needs gathering, assign a picker, scan as you pick, and update stock once when it's done."
chapter: checkouts
position: 3
learn:
  - How to create a pick list, assign it and set the stock aside.
  - How to pick by scanning or typing, including items with lots and serial numbers.
  - What happens to stock and to anything short when you complete a list.
  - When to cancel a list, and how to print a sheet for picking on paper.
keywords: [pick, picking, pick list, picklist, pick ticket, picking slip, pull list, fulfillment, fulfilment, order picking, kitting, gather, staging, shortage, short pick, scan to pick]
features: [pick_lists]
---
A pick list says what to gather and where to find it: parts for a job, an order to ship, supplies to send to a site. A picker works through it, scanning or typing as they go, and stock changes once, when the list is completed.

## Turn on pick lists
Pick lists are an optional feature. Owners and admins turn them on in **Settings › General**: under **Features**, tick **Pick lists** and choose **Save settings**. **Pick lists** then appears in the menu.

Two permissions are involved:

- People whose role lets them create and assign pick lists can create, edit, ready, cancel and delete lists. The built-in Owner, Admin and Manager roles can.
- People whose role lets them pick items can record picks and complete lists. The Owner, Admin, Manager and Member roles can, and so can the frontline role on crew screens, whose **Pick an order** button opens the lists assigned to them. See [Crew screens for frontline staff](/help/crew-screens).

## How a list moves along
| Status | What it means | Stock |
|---|---|---|
| **Draft** | Being put together. You can still edit or delete it. | Nothing changes. |
| **Ready to pick** | Handed over to pick. | The stock is reserved, but stays on hand. |
| **Picking** | Someone has started recording picks. | Still on hand. Picks are saved as they happen. |
| **Completed** | Done. | What was picked is removed from stock, or moved, in one stock change. Anything not picked is recorded as short. |
| **Cancelled** | Not going ahead. | Reservations are released. Nothing changes. |

The **Pick lists** screen opens on **Open** lists (draft, ready and being picked), newest first. **Mine** shows the open lists assigned to you, and **Completed** and **Cancelled** show finished ones. Each row shows the reference (like PL-00012), the name, how many items, the picker and the due date, with how far along it is while it's being picked.

![The Pick lists screen on the Open tab, with one list ready to pick and one draft, each with its picker and due date](pick-lists-list "Pick lists")

## Create a pick list
Choose **New pick list**. Fill in the top of the form:

- **Name**: starts as "Pick list" and today's date. Change it to something the picker will recognize.
- **Picker**: the person who'll pick it, or **Anyone**.
- **Due**: the date it's needed by.
- **When completed**: **Remove from stock (shipped or used)** for things leaving your inventory, or **Move to another location** for things going to another place you track, such as a van, a job site or a staging area.
- **Move to**: the place picked items go to. Only when the list moves stock.
- **Job reference**: in trades, construction, auto repair and facilities, or when the list already has one. Optional: the work order or job number it's for, up to 60 characters.
- **Order or customer reference**: an order number or customer name. Optional.

Then add the lines. For each, choose the **Item**, where to pick it from (**Pick from**), and the **Quantity**. **Add item** adds another line; × removes one. Lines left without an item are ignored. **Notes for the picker** is shown at the top of the list while they pick. Choose **Save**.

The list is saved as a draft with its own reference number. Nothing is reserved yet, and **Edit** lets you change anything. Only drafts can be edited. A draft that isn't going ahead can be deleted: see [Cancel a list](/help/pick-lists#cancel-a-list).

![The New pick list form with picker, due date, what happens when completed, and lines for item, pick-from place and quantity](pick-lists-new "Pick lists › New pick list")

## Get it ready to pick
When the list is right, choose **Ready to pick** on its page. The stock on each line is reserved at its pick-from place, the list can no longer be edited, and it's ready for the picker.

Reserving doesn't take anything off the shelf. It keeps the stock from being suggested for moves elsewhere.

For items tracked by lot, Magpie chooses the lots when the list becomes ready: the first to expire first, skipping expired lots and stock that other lists, ready or being picked, will take. If one lot doesn't have enough, the line is split across lots. If no lot has stock there, the picker chooses one while picking. See [Lots and serial numbers](/help/lots-and-serials).

## Pick the items
Open the list. Lines are sorted by place, then item, so the picker can walk the shelves in order. Each line shows the item, where to pick it from, how many are there, and how many are picked of how many requested.

There are several ways to record a pick:

- **Scan to pick**: opens the camera. Each scan of an item's barcode adds one to its line, and the camera stays open for the next item. A hand scanner works too, as long as you're not typing in a box.
- Type the number picked in a line's box. Press Enter to save it and move to the next line.
- The ✓ button on a line marks all of it picked.
- **One at a time**, where a phone or tablet starts (a computer opens on the list): one line, with a tally clicker under it. Each press of **+1** is a pick, and the − button takes one back. Dragging the ribbed wheel sideways picks several at once, and tapping the number types it. It stops at what the line asks for. **Next item** goes to the next line still to pick, and after the last one **Finish** says how many are still to pick, with **Complete pick list** right there. Lines with serial numbers are scanned or chosen as usual. **List** shows them all again.

A line turns green once it's fully picked, and the progress at the top shows how far along the list is. You can't pick more than a line asks for. Picks are saved straight away, so someone else can pick up where you left off, but they need a connection.

![A pick list on a phone, one line at a time: 50% picked, the Scan to pick button, an oil filter with where to pick it and how many are there, and the tally clicker under it with 2 ea to pick](pick-lists-picking-phone "Picking a list")

### Items with serial numbers
Pick each one by its serial number: scan the serial number's label, or choose it from the **Serial** list on the line. Only serial numbers in stock at that place, and not already on another open list, are offered. The serial numbers picked appear on the line; × takes one off.

### Items tracked by lot
Each line shows its **Lot**. If the lot on the shelf is a different one, choose it from the list on the line. Expired lots aren't offered, and you can't pick more from a lot than is in it.

### Lists assigned to someone
When a list has a picker, only that person and people who can create pick lists can record picks on it.

## Complete the list
When the picking is done, go to **Finish picking** at the bottom of the list. If anything couldn't be found, type why in **Reason for anything short (optional)**. Then choose **Complete pick list** and confirm.

Magpie records one stock change for the whole list:

- **Remove from stock (shipped or used)**: picked items leave stock with the reason **Picked**.
- **Move to another location**: picked items move from where they were picked to the **Move to** place.

Any line picked short keeps what was picked, and the shortage is recorded with your reason (or "Not enough found" if you left it blank). The reason shows on the line. The reservations are released, and **See the stock changes** opens the stock change the list made.

The list's job reference goes on the stock change. When the list removes stock, what was picked counts as usage, so filtering **Reports › Usage and dead stock** by that job reference includes it. A list that moves stock isn't usage.

> Warning: Completing updates stock and can't be undone from the list. If there's less on hand than was picked, Magpie stops and says so (unless your organization allows negative stock). Fix the picked quantity, or count that place, then complete again.

![A completed pick list with one line picked short and the reason Not on the shelf](pick-lists-completed "A completed list with a shortage")

## Cancel a list
If a list that's ready or being picked isn't going ahead, people who can create pick lists choose **Cancel list** under **Finish picking**. The reservations are released and stock doesn't change. Completed lists can't be cancelled.

A draft has nothing reserved, so it's deleted instead: choose **Delete draft** beside *Draft — no stock is reserved yet* and confirm. The deletion is recorded in the [audit log](/help/security#audit-log-and-user-activity).

## Print a picking sheet
**Print** at the top of any list opens a PDF to print or share. It has your logo, the reference and name, the status, job reference, order or customer reference, picker and due date, then a table sorted by place: a tick box, **Location**, **Item**, **SKU**, **Requested** and **Picked**. Lot-tracked lines show their lot, serial-numbered lines have a space to write the serial numbers, and **Picked** is filled in for anything already picked.

Paper is handy where phones aren't. Record what was picked on the list in Magpie before completing it, because the sheet doesn't change stock.

## Related guides
- [Scanning barcodes and QR codes](/help/scanning)
- [Lots and serial numbers](/help/lots-and-serials)
- [Moving stock between locations](/help/moving-stock)
