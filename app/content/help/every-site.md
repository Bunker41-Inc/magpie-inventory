---
title: "Every site at once"
summary: "Compare stock at every site side by side, see what's low where, and move spare stock before buying more."
chapter: stock
position: 4
learn:
  - How to compare an item's stock at every site, or at the places inside one site.
  - What the low and out markers mean, and how to see only the items that need attention.
  - How Magpie works out which moves would cover a shortfall without a purchase.
  - How to make the suggested moves, and what gets recorded.
keywords: [sites, every site, stock by site, compare, side by side, multi-site, multi-location, branches, stores, warehouses, vans, fleet, transfer, rebalance, balance stock, move before you buy, spare stock, minimum, low stock]
audience: managers
---
**Every site** puts your places next to each other: one column per site, one row per item, with what's low at each. When a place is below its minimum and another can spare the stock, it suggests the move, so you only buy what moving can't cover.

## Open Every site
Go to **Locations** and choose **Every site** (it appears once you have more than one location).

A site is one of your top-level places: a warehouse, a store, a van, a job site. Each site's figures include everything inside it, so a warehouse counts all of its aisles, shelves and bins. If you only have one top-level place, its places inside are shown as the sites instead.

Everyone can open Every site, and each person sees the places they have access to. If someone's access is limited to certain locations, those are their sites. Values only show for people whose role lets them see costs.

![Every site at Kestrel Steel: cards for the stores, the shop, four field service trucks and a job site, then Move before you buy with two suggested moves](sites-overview "Locations › Every site")

## The site cards
Above the cards, a line gives the same totals as **Stock health** on Home: how many items are low and out of stock across every site, counting each item's own minimum against its total as well as the minimums set at each place.

Each site has a card with:

- its name (open it to go to that location);
- how many items are in stock there, and their value;
- how many minimums inside it are **out** or **low**, **Nothing below a minimum** when its minimums are all met, or **No minimums here** when none are set inside it (an item's own minimum covers all your stock, so it isn't counted for one site);
- **Compare inside**, when the site has places inside it.

**Compare inside** shows the same page for that site's places: the aisles of a warehouse, the rooms of a store, the vans of a fleet. A trail at the top (**Every site** › the site) takes you back up.

## The items table
**Items at each site** lists every item that's in stock at one of these sites or has a minimum at one. For each site, a cell shows:

- the quantity there, including everything inside the site, or – when there's none;
- **min** and a number when a minimum is set on the site itself;
- **Low** (amber) or **Out** (red) when a minimum anywhere inside that site is at or below its level. A truck's column turns amber when one of its bins is low.

**Total** at the end adds up the sites, and says **Low** or **Out** when the item's own minimum is met or passed by everything you have. Above the table, search by name, change **All items** to **Low or out** to see only what needs attention (low at a site, or low overall), or pick a category (the categories inside it come too). The table shows 50 items at a time; on a phone, swipe it sideways to see more sites.

Minimums by location are set on each item's page; see [Minimums and reordering](/help/reordering).

![The items table on Every site, with each site's quantity, minimums and amber and red cells for low and out stock](sites-table "Every site › Items at each site")

## Move before you buy
When a place is below its minimum and stock elsewhere could cover it, **Move before you buy** appears above the table. Each row says which item, how many, **From** where and **To** where. The heading says how many shortfalls the moves cover without a purchase.

### What counts as spare
Magpie only suggests moving stock a place can do without:

- A place with its own minimum keeps more than that minimum. It only gives what it has above it, so the move doesn't make it low.
- The same goes for every minimum around it. Stock on a shelf isn't taken if that would leave the warehouse around it at its minimum, unless the stock is staying inside that warehouse.
- Stock with no minimum around it, like a central storeroom, can all be moved.
- Stock reserved for a pick list stays where it is.
- Stock already inside the place that's short doesn't count.
- Anything already on order for that place counts first, so moves only cover what an order won't.

Within those rules, the biggest piles are used first. A move covers enough to bring the place back to its minimum, or to its usual reorder quantity if that's more. Stock is only suggested from places you can see.

Nothing is saved: the suggestions are worked out each time you open the page. Once the moves are made, those places are no longer short and the suggestions disappear.

## Make the moves
The rows you can make are ticked. Untick any you don't want and choose **Make selected moves**. Each one is made as an ordinary move with the note *Moved to cover the minimum at* the place, and recorded in **Activity** with the type **Moved** (see [Moving stock between locations](/help/moving-stock)).

- Magpie works the moves out again when you choose the button and makes only those still needed. If stock changed in the meantime and nothing is needed any more, it says so; choosing the button twice moves nothing the second time.
- Items with serial numbers aren't ticked. Use **Choose units** on that row to open the move with the places filled in, and pick the units there.
- You need to be able to move stock at both places. If you can't, the row can't be ticked, and people who can't move stock at all see *Ask someone who can move stock to make these moves.*

The same suggestions appear at the top of **Purchase orders › What to reorder**, and the suggested orders below them only cover what moving can't. A finished count's **What to order** shows them too, for what the count covered. See [Minimums and reordering](/help/reordering) and [Counting your inventory](/help/counting#from-a-count-to-an-order).
