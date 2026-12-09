---
title: "Adding, removing and correcting stock"
summary: "Record what came in, what was used or written off, and fix a number that's wrong."
chapter: stock
position: 1
learn:
  - How to add, remove or set the quantity of an item at one place, and which reason to choose.
  - How to write off waste, damage and loss so the waste report adds it up.
  - How lots and serial numbers work when you update stock.
  - What happens when someone else changed the number while you were looking.
  - What Magpie records for every change, how Undo takes back a mistake straight away, and how to fix one later.
keywords: [undo, undone, adjust, adjustment, update stock, add stock, remove stock, set quantity, correct, correction, reason, write off, write-off, waste, damaged, lost, shrinkage, found, returned, received, starting stock, lot, serial number, negative stock, stock in, stock out]
---
**Update stock** is how you change the quantity of one item at one place by hand: something arrived, something was used, something broke, or the number on screen is wrong. Every change goes into the history with who made it, when, where and why.

To move stock from one place to another, use **Move** instead (see [Moving stock between locations](/help/moving-stock)). To check a whole shelf or store, run a count (see [Counting your inventory](/help/counting)).

## Open Update stock
You can start from several places:

- **An item's page**: choose **Update stock** under the quantity. To change the stock at one particular place, choose the pencil next to that place under **Where it is**. For an item with lots, each lot has its own pencil.
- **Home**: the **Update stock** tile. Scan the item with the scanner at the top (press **SCAN** to open the camera, then again to read the code), or type its name, SKU, part number or barcode in the search box and tap it.
- **A location's page**: **Update stock** above **What's here** opens the same search with that place already chosen.

The built-in Owner, Admin, Manager and Member roles can update stock, and so can the frontline role on crew screens. Viewers can't. If someone's access is limited to certain locations, they can only update stock there.

![The Update stock form for an oil filter, with the location, Added, Removed and Set to, the quantity with minus and plus buttons, the reason and a note](stock-update-form "Update stock")

## Add, remove or set
The top of the form shows the item, how many there are in total and a **Change** button to pick a different item. Then:

1. **Location**: the place whose stock is changing. The places that have the item come first, each with how much is there, then the places you used lately, then the rest. It starts where you last took this item from if there's still some there, otherwise where most of it is. The line under it shows how many are there now; when you remove more than that, *Only 4 ea here* shows under **Quantity**.
2. **What happened?**: choose **Added**, **Removed** or **Set to**.
3. **Quantity**: how many came in or went out. Type it, or use − and +. For **Set to**, the field becomes **New quantity** and starts at today's number: enter what's really there.
4. **Reason**: why it changed (see below). **Set to** always records the reason **Correction**, so the reason list disappears.
5. **Job reference**: in trades, construction, auto repair and facilities. Optional: the work order or repair order number, up to 60 characters. It's also filled in when **Use on a job** sends you here for an item with serial numbers.
6. **Note**: anything worth knowing, up to 500 characters. For **Set to** this becomes **Why is it changing?** and you must fill it in.

Choose **Save**. You go back to the item, with a message saying it was updated. If you set a quantity to the number it already was, nothing is recorded and Magpie tells you there was no change.

Quantities follow the item's unit. Items counted in whole units take whole numbers; items kept in metres, litres or kilograms can take decimals, up to the places their unit allows.

> Tip: Use **Added** and **Removed** whenever you know what came in or went out. They change stock by a difference, so they stay right even if someone else changes the same shelf at the same moment. Keep **Set to** for when you've checked the shelf and the number on screen is wrong.

### Choose a reason
The reason is what reports group by, so pick the one that says what happened.

| What happened | Reasons you can choose |
|---|---|
| **Added** | **Received**, **Found**, **Returned**, **Correction**, **Starting stock** |
| **Removed** | **Used or sold**, **Damaged**, **Lost**, **Correction** |
| **Set to** | Always **Correction** |

- **Received** is a delivery that isn't on a purchase order. Deliveries on an order are received on the order instead (see [Purchase orders and receiving](/help/purchase-orders)).
- **Returned** is stock coming back, such as parts a technician didn't use.
- **Used or sold** is ordinary use. It's what the usage report counts.
- **Starting stock** is for the first quantity of an item you're setting up.

### When there isn't enough
Magpie won't let a removal take a place below zero. You'll see how many are there and how many you asked for. If your team sometimes uses stock before it's been recorded as arriving, an owner or admin can tick **Allow negative stock** in **Settings › General** under **Stock rules**. Leaving it off is safer.

## Write off waste, damage and loss
Removing stock as **Damaged** or **Lost** on Update stock writes it off. So do the reasons on the write-off screen that businesses with frontline staff get: **Log waste** in cafés, kitchens and salons, **Damaged or missing** in shops, **Damaged or lost** elsewhere. That screen offers the reasons for your kind of business, such as **Expired**, **Went bad**, **Spilled or dropped** and **Made wrong**, and shows what was written off today. Its amount starts at your usual one for the item, the one you entered most often in your last ten write-offs of it, and says so (*Your usual: 2 ea*). See [Crew screens for frontline staff](/help/crew-screens).

Every write-off, from either screen, appears in **Reports › Stock movements › Waste and write-offs** with why, who and what it cost (see [Reports and exports](/help/reports)).

## Lots and serial numbers
Items that track lots or serial numbers need a little more on the form. See [Lots, expiry dates and serial numbers](/help/lots-and-serials) for how to turn them on.

**Lots.** When you add stock, enter the **Lot number** (existing lots are suggested as you type) and when it **Expires**. A lot number the item doesn't have yet is created when you save; for an item that keeps track of expiry dates, a new lot needs its date. When you remove or set stock, choose the **Lot** from the ones at that place; each shows its expiry date and how many are there. The line under **Location** lists the lots at that place.

**Serial numbers.** Items with serial numbers have **Added** and **Removed** only, because each unit is counted one by one. To add, type the **Serial numbers** one per line (commas work too); new ones are added to the item, and one that's already in stock can't be added twice. To remove, tick the serial numbers that are leaving from the list of those in stock at that place. A serial number removed as **Lost** is marked lost; other removals mark it not in stock.

![Update stock for a grease cartridge kept in lots, with Removed chosen, the lot here and how many it holds, and a Lot list to choose from](stock-update-lots "Update stock › Removed, with lots")

## When someone else changed it first
**Set to** replaces a number, so Magpie checks that the number you were looking at is still the real one. If someone else changed that item at that place after you opened the form, saving stops and the form tells you the new quantity and the one you saw. Look at the shelf again, fix **New quantity** if you need to, and save again to apply it. Nothing is overwritten without you seeing the latest number first.

**Added** and **Removed** don't need this check: they add or take away a difference, so both changes count.

Pressing **Save** twice, or saving again after the connection dropped, records the change once.

## What gets recorded
Each saved change becomes an entry in **Activity** with the type **Stock updated**, and a line in the item's **History**. It records:

- who made it and when;
- the item, the place, and the lot or serial number;
- the reason, the change (+ or −) and the quantity at that place afterwards;
- the note and the job reference, if you gave them.

Entries can't be edited or deleted afterwards. See [Activity and history](/help/activity).

## When a change needs approval
Your organization can require someone to approve stock changes before they apply. When that's on for you, the form says so above **Location**, for example *Changes of more than 10 units here need approval before stock changes.* Saving then sends a request instead of changing stock, and you see its number, such as ADJ-000012. The item's page lists it under **Waiting for approval** until someone decides. See [Approving stock changes](/help/approving-stock-changes).

## Undo a change
Made a mistake just now? After you save on **Update stock**, **Use**, **Damaged or lost**, **Move**, a kit or **Check out**, the message at the bottom of the screen offers **Undo** for 30 seconds. Choose it and Magpie puts the stock back as it was and says what it did, such as *Undone. Put back 2 ea of Gloves at Shop.* A check-out that's undone is no longer out.

Undo doesn't erase anything. It records the opposite change, of the type **Reversed** with the note *Undone by* and your name, and both stay in the history (see [Activity and history](/help/activity)).

- Only the person who made the change sees **Undo**, and only for 30 seconds.
- Undo isn't possible once anything else has changed that item at that place, because putting it back would then be wrong. Magpie says so: put it right on **Update stock**.
- A change that went for approval and is still waiting is withdrawn instead, so it won't change stock. Once someone has approved it, ask them to reverse it in **Activity**.
- If undoing it would now need approval (your organization turned approvals on since, say), Magpie says so: put it right on **Update stock**, which sends it for approval.
- Undo needs a connection. With none, the message says so. If a change to the same item is still waiting to send from this device, it says that too: remove that change under **Waiting to send** instead.

## Fix a mistake
If a change was wrong and it's too late to undo, record another one that puts it right: remove what was added by mistake, or use **Set to** with a note. People who can approve stock changes can also open the entry in **Activity** and choose **Reverse change**, which records the exact opposite change and keeps the original in the history. See [Reverse a change](/help/activity#reverse-a-change).
