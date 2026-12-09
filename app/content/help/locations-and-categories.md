---
title: "Locations, categories and tags"
summary: "Three ways to organize your inventory, when to use each, and how to set up places inside places."
chapter: items
position: 3
learn:
  - When to use a location, a category or a tag.
  - How to set up places inside places, add several at once, and what makes a place a site.
  - How to move or archive a place.
  - How to manage categories and tags.
keywords: [location, place, site, warehouse, store, room, shelf, bin, aisle, van, truck, vehicle, job site, sublocation, nested, hierarchy, category, subcategory, folder, subfolder, group, tag, label, organize, structure, archive location]
audience: managers
---
Magpie gives you three ways to organize. Only locations say where stock physically is. Categories and tags organize your item list and reports, and neither changes stock.

## Which one to use

| Way to organize | What it answers | How many per item | Good for |
|---|---|---|---|
| **Location** | Where is it? | As many as it's stocked in, each with its own quantity | Warehouses, rooms, shelves, bins, vans, job sites |
| **Category** | What kind of thing is it, and where do I find it in the list? | One | Browsing, counts and reports: *Hydraulics › O-rings* |
| **Tag** | What else is true about it? | Any number | Cross-cutting labels: *Critical spare*, *seasonal*, *client: Rivera* |

If you only use one, use locations. Add categories when the item list gets long or you want counts and reports split by kind of thing. Use tags for anything that cuts across categories.

## Locations
A location is a real place where stock sits. It can be as big as a warehouse or as small as a bin, and the same item can have stock in many of them.

Owners, admins and managers can add and change locations: their role can **Create, edit and label locations**. People kept to certain places can add places inside those, but not inside other places.

### Add a place
Go to **Locations** and click **Add location**.

- **Name**: like *Main warehouse*, *Van 2* or *Shelf B*. Names must be different within the same place, so every aisle can have its own *Shelf B*.
- **Type**: Warehouse, Store, Building, Room, Area, Aisle, Shelf, Bin, Vehicle, Job site or Other. Magpie picks one from the name as you type (*Van 2* becomes Vehicle); change it if it's wrong. It only sets the icon.
- **Inside another place?**: choose the place it's in, or leave **No, it's a place of its own**.
- **Address** and **Notes**: optional.

Click **Add location**.

To add a row of shelves or bins in one go, click **Adding several? Put one name per line** and type one name per line. A range adds one place for each: *Bin 1-12* adds *Bin 1* to *Bin 12*, *Bin 01-12* keeps the zeros (*Bin 01*, *Bin 02*…), *A1-A6* adds *A1* to *A6*, and *Shelf A-F* adds *Shelf A* to *Shelf F*. Under the box, Magpie shows what will be added, like **Adds 12 places: Bin 1, Bin 2, Bin 3 … Bin 12**. Up to 200 can be added at a time. They're all added inside the same place, or none are if one name has a problem. If you leave the type as it is, each one's type is guessed from its own name.

![The Add location form with several names, one per line, going inside an aisle](locations-new "Locations › Add location")

### Places inside places
Places can sit inside places up to 10 levels deep: *Warehouse › Aisle 3 › Shelf B › Bin 4*. Stock in a place inside another counts toward it, so the stock at *Van 3* includes the bins in the van. That holds for filters, minimums, counts, reports and a place's own page.

On a place's page, **Add inside** starts a new place already inside it, and brings you back to it after saving, ready for the next one.

Wherever you choose a place, places are listed as a tree: each place, then the places inside it, in their order, with numbers counting up (*Aisle 2* before *Aisle 10*), each by its full path, such as *Stores › Aisle 01 › Shelf B*. Messages and lists name a place by as much of its path as tells it apart from your other places: *Aisle 01 › Shelf B* when every aisle has a *Shelf B*, *Receiving* when there's only one.

The **Locations** page shows your places as a tree, each with its type and how many sublocations and items it holds. The arrow beside a place opens or closes what's inside. Once you have more than 15 places, the tree starts with only the top level open and gets **Filter by name**, **Expand all** and **Collapse all**.

![The Locations tree with top-level places, their sublocations and item counts](locations-tree "Locations")

### Sites
Your top-level places, the ones not inside anything, are your sites: a store, a warehouse, a van. If you have only one top-level place, the places directly inside it are treated as the sites instead.

Sites matter when you want to see everywhere at once. **Every site** on the Locations page shows each item's stock at each site side by side, with what's low where. See [Every site at once](/help/every-site).

### What a place's page shows
Click a place to open it. Across the top:

- **Add inside** and **Edit**, for people who can manage locations.
- **Labels**: shelf labels for this place and the places directly inside it. See [Printing labels](/help/printing-labels).
- **Count here**: a new count of this place, for people who can set up counts. See [Counting your inventory](/help/counting).

Below are the places inside it, then **What's here**: every item with stock in this place or anywhere inside it, with where exactly and the lot, if any. **Search in** the place's name narrows the list. **Update stock** and **Move stock** work from here too. At the bottom is the place's **Location code**, which its label carries.

### Move or archive a place
To move a place, click **Edit** and choose another place in **Inside another place?**. The places inside it, and the stock in all of them, move with it.

**Archive location** at the bottom of a place's page hides a place you no longer use. It disappears from the Locations list, search and the place lists on forms, and it's left out of new counts. Its history stays. You can't archive a place that still holds stock, including in places inside it: move or remove that stock first (see [Moving stock](/help/moving-stock)).

To bring one back, open **Archived places** at the bottom of **Locations** and click **Restore** beside it, or click **Restore** in the Archived banner on its page. Restoring is recorded in the [audit log](/help/security#audit-log-and-user-activity).

## Categories
Categories organize your item list, like folders on a computer: *Power tools › Drills*. Each item has one category, wherever its stock is. Categories don't change where stock physically is.

Categories can sit inside other categories, up to 10 levels. Wherever you choose a category, the categories inside it come too:

- **Counts**: a count of a category counts everything in it and in the categories inside it.
- **Reports**: the **Category** filter includes the categories inside the one you choose. The accuracy trend and inventory valuation reports compare your top-level categories.
- **Every site**: the **Every category** filter works the same way.

People who can edit items can manage categories:

- **New category**: on **Items**, click **New category**, give it a name and choose **Inside** (or **Top level**), then **Create category**. Opening a category first makes the new one inside it.
- **Rename or move**: open the category and click the pencil. Change the name or choose another category in **Inside**, then **Save**. Its items and the categories inside it move with it.
- **Delete**: in the same window, click **Delete**. Only an empty category can be deleted; move its items and categories out first.
- **File items**: choose the **Category** on the item form, or tick several items in the list and use **Move to category…**.

Browsing and searching categories is covered in [Finding and changing many items](/help/finding-items#browse-by-category).

## Tags
Tags are free labels. An item can have any number, and you make a new one by typing it.

- **On an item**: type tags in **Tags** on the item form, separated by commas. Tags you've used before are suggested.
- **On many items**: tick them in the item list, type in **Add tags** and click **Apply**. Their existing tags stay.
- **Find by tag**: click a tag on an item's page, or choose it in the item list's **Tag** filter. Several reports filter by tag too.

Owners and admins can tidy tags in **Settings › Tags**. Each tag shows how many items have it. Change the name and click **Rename**, or click **Delete** to remove the tag from every item. Both change every item that has it.
