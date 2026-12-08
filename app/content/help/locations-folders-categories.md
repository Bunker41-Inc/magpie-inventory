---
title: "Locations, folders, categories and tags"
summary: "Four ways to organize your inventory, when to use each, and how to set up places inside places."
chapter: items
position: 3
learn:
  - When to use a location, a folder, a category or a tag.
  - How to set up places inside places, add several at once, and what makes a place a site.
  - How to move or archive a place.
  - How to manage folders, categories and tags.
keywords: [location, place, site, warehouse, store, room, shelf, bin, aisle, van, truck, vehicle, job site, sublocation, nested, hierarchy, folder, subfolder, category, tag, label, organize, structure, archive location]
audience: managers
---
Magpie gives you four ways to organize. Only locations say where stock physically is. The other three organize your item list and reports, and none of them changes stock.

## Which one to use

| Way to organize | What it answers | How many per item | Good for |
|---|---|---|---|
| **Location** | Where is it? | As many as it's stocked in, each with its own quantity | Warehouses, rooms, shelves, bins, vans, job sites |
| **Folder** | Where do I file it in the list? | One | Browsing a long list: *Hydraulics › O-rings* |
| **Category** | What kind of thing is it? | One | Reports, counts and comparisons: *Consumables*, *Wear parts* |
| **Tag** | What else is true about it? | Any number | Cross-cutting labels: *Critical spare*, *seasonal*, *client: Rivera* |

If you only use one, use locations. Add folders when the item list gets long. Use categories when you want reports or counts split by kind of thing, and tags for anything that cuts across folders.

A folder and a category can look alike. The difference: folders nest and are for finding things; categories are a flat list you report and count by. *Hydraulics › O-rings* is a good folder; *Consumables* is a good category, because O-rings, rags and grease are all consumables in different folders.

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

To add a row of shelves or bins in one go, click **Adding several? Put one name per line** and type one name per line. They're all added inside the same place, or none are if one name has a problem. If you leave the type as it is, each one's type is guessed from its own name.

![The Add location form with several names, one per line, going inside an aisle](locations-new "Locations › Add location")

### Places inside places
Places can sit inside places up to 10 levels deep: *Warehouse › Aisle 3 › Shelf B › Bin 4*. Stock in a place inside another counts toward it, so the stock at *Van 3* includes the bins in the van. That holds for filters, minimums, counts, reports and a place's own page.

On a place's page, **Add inside** starts a new place already inside it, and brings you back to it after saving, ready for the next one.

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

## Folders
Folders organize your item list like folders on a computer: *Power tools › Drills*. Each item lives in one folder, wherever its stock is. Folders don't change where stock physically is.

People who can edit items can manage folders:

- **New folder**: on **Items**, click **New folder**, give it a name and choose **Inside** (or **Top level**), then **Create folder**. Opening a folder first makes the new one inside it.
- **Rename or move**: open the folder and click the pencil. Change the name or choose another place in **Inside**, then **Save**. Its items and subfolders move with it.
- **Delete**: in the same window, click **Delete**. Only an empty folder can be deleted; move its items and folders out first.
- **File items**: choose the **Folder** on the item form, or tick several items in the list and use **Move to folder…**.

Folders nest up to 10 levels. A count can be limited to a folder and everything in its subfolders, and several reports filter by folder. Browsing and searching folders is covered in [Finding and changing many items](/help/finding-items#browse-by-folder).

## Categories
A category says what kind of thing an item is. Each item has at most one. Counts can be limited to categories, several reports and **Stock by site** filter by them, and the accuracy trend report compares them.

Owners and admins manage categories in **Settings › Categories**:

- **Add category**: type a **Name** and click **Save**.
- **Edit**: rename it. Items keep it under its new name.
- **Delete**: its items are left with no category. The list shows how many items each one has, and the confirmation says how many will lose it.

![Settings › Categories, listing each category with how many items it has](categories-settings "Settings › Categories")

Choose an item's category on its form, or tick several items in the list and use **Set category…**.

## Tags
Tags are free labels. An item can have any number, and you make a new one by typing it.

- **On an item**: type tags in **Tags** on the item form, separated by commas. Tags you've used before are suggested.
- **On many items**: tick them in the item list, type in **Add tags** and click **Apply**. Their existing tags stay.
- **Find by tag**: click a tag on an item's page, or choose it in the item list's **Tag** filter. Several reports filter by tag too.

Owners and admins can tidy tags in **Settings › Tags**. Each tag shows how many items have it. Change the name and click **Rename**, or click **Delete** to remove the tag from every item. Both change every item that has it.
