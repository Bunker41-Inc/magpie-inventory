---
title: "Minimums and reordering"
summary: "Set a minimum for each item and place, see what's running low, and turn it into purchase orders."
chapter: ordering
position: 1
learn:
  - How to set a minimum for all locations, or a separate one for a single place.
  - What Healthy, Low, Out of stock, On order, Out, not stocked and No minimum set mean on Home.
  - How stock already on order shows, and why it isn't counted as low.
  - How What to reorder works out each amount, after what's on order and what another place can spare.
  - How to make draft purchase orders from the suggestions or a finished count, or, buying at the shop instead, use the shopping list.
keywords: [shopping list, shopping, buy, bought, cash and carry, minimum, min, min qty, reorder, reorder point, reorder level, par, par level, low stock, out of stock, restock, replenish, what to reorder, suggested order, stock health, at risk, safety stock, order what's low, on order, on the way, incoming, not stocked]
audience: managers
---
A minimum is the stock level where it's time to order more. Magpie uses minimums to show what's running low, to warn you about it, and to suggest what to buy.

## Set a minimum
An item can have one minimum for all your locations together, and its own minimum at any place. Use both when they mean different things: a warehouse might want 40 filters in total, while each service van keeps at least 4 of its own.

Magpie keeps one level per item and place: the minimum. Some tools call it a reorder point or a par level. There's no separate maximum; to order more than the minimum at a time, set **Usually reorder**.

People who can edit items can set minimums. By default that's owners, admins, managers and members. Someone kept to certain places can only set minimums for those places.

### For all locations
Open the item, choose **Edit** and find **More details**:

- **Minimum quantity**: the item's total across every location. When the total drops to this number or below, the item is low.
- **Usually reorder**: how many you normally order at once. Without it, suggested orders top up to the minimum, or order about 4 weeks' use for items used often enough to tell.

To give many items the same minimum, tick them in the **Items** list, type the number in **Min qty** and choose **Apply**.

### For one location
Once you have more than one location, the item's page has a **Minimum by location** section. Choose a **Location**, enter a **Minimum** and, if you like, **Usually reorder**, then choose **Add minimum**. Each place shows what's there now, with a **Low stock** or **Out of stock** badge when it's at or below its minimum. Choose **Change** to edit one, or the × to remove it.

Stock in places inside a location counts toward its minimum, so a minimum on a van covers the bins in the van. A place's **Usually reorder** is used only for that place; the item's own amount is meant for every location together.

![The Minimum by location section of an item, with a minimum for a field service truck marked Low stock](reorder-minimums "Item › Minimum by location")

Not sure what minimum to set? Once an item has been used a few times, its page suggests one from how fast it's used and how long the vendor takes, and **Suggested minimums** sets many at once. See [How long stock lasts](/help/forecasting).

> Tip: Moving from a spreadsheet? The import matches columns for the minimum, the reorder quantity, and a minimum and reorder quantity at the row's location. See [Importing items](/help/importing).

## Check your stock health
Low means one thing everywhere in Magpie: at or below a minimum, either the item's all-locations minimum or the minimum at one of its places. The **Stock health** card on **Home** puts every item in one group. The ring shows the share that's healthy, and the line under it says what the groups add up to, such as "1,495 of 30,000 low or out · 82 on order · 9,287 with no minimum".

| Group | What it means |
|---|---|
| **Healthy** | In stock, with a minimum somewhere, and not at or below it anywhere. |
| **Low** | Some stock, but at or below a minimum, even counting what's on order. |
| **Out of stock** | Nothing on hand, with a minimum, and not covered by what's on order. |
| **On order** | At or below a minimum, but open purchase orders will bring it back above. Only with purchase orders on. |
| **Out, not stocked** | Nothing on hand and no minimum: something you don't keep in stock. It isn't counted as at risk. |
| **No minimum set** | In stock, with no minimum for all locations or any place. |

Low and out of stock together are what's at risk: what Needs you counts and What to reorder lists. An item is **Low** when a single place is at or below its own minimum, even if the total looks fine. If you're kept to certain places, only minimums at your places count.

Until any item has a minimum, nothing can be low, so the card offers **Set minimums** instead of a ring. It opens the items with no minimum.

Choose a group to open the item list filtered to it. The same choices are in **Items › Filter › Stock**, along with **In stock** and **Low or out of stock**.

### Stock that's already on order
With purchase orders on, an item's page lists each open order for it, such as "12 ea on order · PO-000040 · due Dec 14", with a link to the order. The item list shows the first one under the item.

When what's on hand plus what's on order is above the minimum everywhere the item is low, the item is covered: its badge is blue instead of red, and it's in the **On order** group rather than Low or Out of stock. The badge says **On the way** once every order for it has been sent to the vendor, and **On order** while one is still a draft or waiting for approval. Covered items don't raise low or out-of-stock alerts, and don't count toward the low row under Needs you. If an order only covers part of the shortfall, the item stays Low.

For a place's minimum, only orders delivering to that place, or a place inside it, count.

![The Stock health card on Home, with Healthy, Low, Out of stock and No minimum set counts](reorder-stock-health "Home › Stock health")

**Needs you** on Home says how many items are low or out and opens the list. With purchase orders on, it also says how many more are already on order, lists orders that haven't been sent yet, and **Order what's low** takes you to **What to reorder**. When they're off, owners and admins see a link to turn them on.

Low and out-of-stock items also raise alerts, unless open orders cover them; see [Notifications and alerts](/help/notifications). For a printable list, use the **Low and out of stock** report in [Reports](/help/reports).

## Buy it at the shop: the shopping list
Buy at the shop or the cash-and-carry rather than ordering from vendors in Magpie? With **Purchase orders** off, the **Shopping list** turns what's low into a list to take with you. Open it from **Shopping list** under the low row in **Needs you** on Home, on a low-stock item list, or on the **Low and out of stock** report. People who can update stock can use it, for the places they can update stock at.

- It lists what's low or out, the same items **Stock health** counts.
- Each line says how much to buy: the item's **Usually reorder** amount, or about 4 weeks' use for items used often enough to tell, or enough to be back above the minimum if that's more. A minimum at one place uses that place's amounts. Change the amount if you bought a different one.
- Each line says where it goes: the place with its own minimum, otherwise where most of the item is.
- Lines are grouped by store: the item's vendor. Items without one are under **No store set**, at the end.

![The Shopping list on a phone, with Print, the items under No store set, each with how much is left, its minimum and where it goes, a box for how many to buy, and Add what I bought at the bottom](reorder-shopping-list-phone "Shopping list")

Tick each line as it goes in the basket. The ticks stay on your phone if you close the page or lose signal. Back at work, choose **Add what I bought**: everything ticked is recorded as received where it goes, one stock change per item, noted *Shopping list*. For items kept in lots, enter the lot number (and the expiry date, if the item keeps one) first. If any line can't be added, nothing is, and the page says which line and why. The message offers **Undo** for 30 seconds. If your organization requires approval for stock changes, the same rules as **Update stock** apply.

**Print** prints the list, grouped by store. Items with serial numbers are added on **Update stock**, where each serial number is entered.

With purchase orders on, the shopping list points to **What to reorder** instead.

## See what to reorder
**What to reorder** needs **Purchase orders** turned on in **Settings › General** under **Features**. Open it from **Purchase orders › What to reorder**, or from **Order what's low** on Home, on a low-stock item list or on the **Low and out of stock** report. People who can create purchase orders can use it; by default that's owners, admins and managers.

The list is worked out fresh each time you open it. Nothing is stored, so once stock is back above its minimums, the row is gone.

### How each amount is worked out
Magpie starts with each place that's at or below its own minimum:

1. It adds what's at the place (including places inside it), what's on order for delivery there, and anything a suggested move will bring in.
2. The shortfall is the minimum minus that total.
3. The suggestion is the place's **Usually reorder**, or the shortfall if that's more. A place with no **Usually reorder** gets about 4 weeks' use there instead, once it's been used often enough to tell.

Then it checks each item's all-locations minimum the same way, counting the place suggestions above as already coming, so nothing is ordered twice. That suggestion uses the item's own **Usually reorder**, or about 4 weeks' use without one (see [How long stock lasts](/help/forecasting)).

**On order** is what's still to arrive on orders that are **Draft**, **Waiting for approval**, **Approved**, **Ordered** or **Partly received**. Drafts count, so making drafts twice doesn't double the order. For a place's minimum, only orders delivering to that place or a place inside it count. When an order is closed short, what didn't arrive stops counting as on order and shows up here again.

> Note: An item sitting exactly at its minimum is only suggested if it has a **Usually reorder** amount. Without one, there's nothing to top up yet.

If an item has a pack marked **For orders** (a case of 12, say), the suggestion also shows how many packs that is, and the order is made in whole packs. See [Units and packs](/help/units-and-packs).

### Move before you buy
Before buying for a place, Magpie checks whether another location can spare the stock. Those moves are listed first, under **Move before you buy**, with the **Move** amount, **From** and **To**.

Stock can be spared when moving it keeps the place it comes from, and any location around it that has a minimum, above that minimum. Stock with no minimum around it can all be moved. The biggest piles are used first.

Tick the moves you want and choose **Make selected moves**. Each one is recorded as an ordinary move, with the note "Moved to cover the minimum at" the place. You need permission to move stock at both places; otherwise the row can't be ticked. For items with serial numbers, choose **Choose units** to pick them on the move screen. If stock has changed since the list was made, Magpie only makes the moves that are still needed.

The orders under **Then buy** cover only what moving can't, and a row says "after moving" with the amount. To buy everything instead, choose **Show everything as a purchase**. **Move spare stock first** turns moves back on. [Every site at once](/help/every-site) also lists these moves.

![What to reorder, with Move before you buy above the list of suggested purchases](reorder-suggestions "Purchase orders › What to reorder")

### Read the list
The line at the top says how many rows there are, and how many low items aren't listed because they're already on order. The most urgent come first: out of stock, then the furthest below the minimum for its size (2 of 10 before 4 of 6).

Under each item, a line says why it's there, such as "min 9 · have 4 · 12 on order", with anything a move brings in or other rows already plan for its places, and "4 weeks' use at about 2 a day" when the amount comes from how fast it's used. Each row shows **Suggested**, **Minimum**, **On hand**, **On order**, **Cost** (the item's cost for the suggested amount), **For** (the place, or **All locations** for the item-wide minimum) and **Vendor**. On a phone, the vendor and place sit under the item too, so nothing needs a sideways swipe. With more than one vendor, a **Vendor** menu narrows the list to one. Long lists come 100 rows a page.

Above the list, **Order total** adds up every row on every page at each item's cost, with a subtotal for each vendor. Rows for items without a cost aren't in the total, and it says how many.

Items need a vendor before they can be ordered, so a row without one can't be ticked. **Set a vendor** opens the item to add one. See [Vendors](/help/vendors).

If you're kept to certain places, you see the minimums for those places, and moves only from places you can see.

## Create orders from the list
To order everything, choose **Draft orders for all, one per vendor** under the order total. It drafts every row with a vendor on every page, however many lines that is. With the list narrowed to one vendor, it drafts that vendor's rows.

To pick, untick the rows you don't want and choose **Create draft orders** at the bottom. Only ticked rows on the page you're looking at are used.

Either way, Magpie makes one draft for each vendor and delivery place:

- Rows for a place's minimum are delivered to that place.
- Rows for an all-locations minimum are delivered to your first location (the first top-level place you set up). You can change it on the draft.
- Items with a pack for orders are ordered in whole packs, with the pack size as **Per package** and a unit cost of the item's cost times the pack size.
- The item's vendor part number is copied onto the line, for the PDF.
- If the vendor has a lead time, the draft expects delivery that many days from today. Without one, how long the vendor's orders usually take is used, once 3 have arrived.

One draft opens straight away; several take you to the purchase orders list. Nothing is ordered yet: check each draft, change amounts if you need to, and submit it. See [Purchase orders and receiving](/help/purchase-orders).

## Order from Needs attention
**Notifications › Needs attention** groups low and out-of-stock alerts by vendor ("Northern Filtration: 12 low or out"). **Order these** on a group drafts orders for just that vendor's items, worked out as **What to reorder** does, and **Move before you buy** shows when another place can spare some first. See [Alerts and notifications](/help/notifications).

## Order after a count
A count is often when you find out what's short. When a count is completed, its review page shows **Order what's low**. Choose **What to order** to see what the count covered that's at or below a minimum, grouped by vendor, with **To order**, **Counted**, **Minimum** and **On order** for each item.

The amounts are worked out the same way as **What to reorder**, for the items the count covered: a place's minimum when the count counted the item there, and the all-locations minimum when it counted the item anywhere. Moves are suggested here too.

Choose **Create draft orders** to get one draft for each vendor and delivery place. Each draft remembers the count: the order shows **From count**, and the count lists its orders. See [Counting your inventory](/help/counting).

![What to order after a completed count, with items grouped by vendor](reorder-from-count "Count › What to order")
