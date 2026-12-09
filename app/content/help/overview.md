---
title: "How Magpie works"
summary: "The map of Magpie: organizations, places, items and stock, the record of every change, roles, and the main screens."
chapter: start
position: 1
learn:
  - How organizations, sites, places, items and stock fit together.
  - Why every stock change is recorded, and how a mistake is put right.
  - What roles decide, and what frontline staff see instead of the full app.
  - How to find your way around with the sidebar, the tab bar, Home, Search, Scan and More.
keywords: [overview, introduction, basics, concepts, how it works, navigation, menu, dashboard, home, sidebar, tab bar, more, stock health, count freshness, sites, places, roles]
---
Magpie keeps track of what you have and where it is, for a team working in one place or many. This guide is the map: the main pieces, how they connect, and where each one lives on screen.

## Organizations
An organization is one business's inventory: its places, items, stock, people and settings. Everything you see belongs to the organization you're in, and nothing crosses between organizations.

One login can belong to several organizations, with a different role in each. To switch, open the organization's name at the top of the sidebar, or tap **More** and then **Switch** on a phone. **New organization** in the same menu starts another one. See [Organizations](/help/organizations).

## Places and sites
**Locations** are the real places where you keep things: warehouses, rooms, shelves, bins, vans and job sites. A place can sit inside another, as deep as you need: *Warehouse › Aisle 3 › Shelf B*. Magpie shows the full path wherever a place is named, because shelf names repeat from aisle to aisle.

A place that isn't inside another one is a *site*: a store, a warehouse, a van. Once you have more than one place, **Locations › Every site** shows each item's stock at each site side by side.

Places are not the same as categories. A category organizes your item list, the way folders organize files; a place is where stock physically sits. An item has one category but can be stocked in many places. See [Locations, categories and tags](/help/locations-and-categories) and [Every site at once](/help/every-site).

## Items and stock
An item is anything you keep track of: a part, a product, a tool, a supply. It has a name and can carry a SKU, barcodes, photos, a unit of measure, a cost and a price, a vendor and a minimum. See [Adding items](/help/adding-items).

Stock is kept per place. The same item can have 12 on a shelf in the stockroom and 3 in a van; its total on hand is the sum of every place. The **Where it is** section of an item's page lists each place and how many are there.

A minimum (a reorder point or par level) says when an item is running low. You can set one for the item across every place, and a separate one for a particular place, like each van. See [Reordering](/help/reordering).

Some items need more than a number: batches with expiry dates, or single tools tracked by serial number. Those are optional features, covered in [Lots and serial numbers](/help/lots-and-serials).

## How stock changes
Stock never changes on its own. It changes when someone does something that says why:

- **Update stock** adds, removes or corrects stock with a reason. See [Updating stock](/help/updating-stock).
- **Move stock** takes it from one place to another. See [Moving stock](/help/moving-stock).
- A finished count corrects stock to what was really there. See [Counting your inventory](/help/counting).
- Receiving a purchase order, checking tools out and back in, using stock on a job and importing a file each change stock too.

When your organization requires approvals, some of these changes wait for an approver before stock moves. See [Approving stock changes](/help/approving-stock-changes).

## Every change is recorded
**Activity** lists every stock change: what changed, where, who did it, when and why. You can filter it by **Type**, **Person**, **Location** and dates. Each item's page has its own **History** too.

Records in Activity can't be edited or deleted. A mistake is put right with a *reversal*: a new record that undoes the old one, so both stay visible. People whose role lets them approve stock changes can reverse a change. See [Activity](/help/activity).

## Roles decide what people can do
Everyone in an organization has a role. Magpie comes with these built-in roles:

| Role | What it's for |
|---|---|
| Owner | Full access, including billing and ownership. |
| Admin | Full access except billing. |
| Manager | Runs day-to-day inventory: counts, purchasing, approvals and reports. |
| Member | Adds items, updates stock, counts and checks items in and out. |
| Frontline role | Counts and does the everyday jobs on simple screens. It's named for your kind of business: Crew, Store staff, Technician and so on. |
| Viewer | Can look but not change anything. |

Owners and admins can copy a role and change what it allows, and can limit a person to the places they work. Costs and inventory value are hidden from roles that aren't allowed to see them. See [Team and roles](/help/team-roles).

## Frontline staff get simpler screens
A role can use the *crew screens*. People with that role see **Today** as their Home: the counts they can do, big buttons for their everyday jobs (such as logging waste or checking in a delivery), stock to use first, and what was written off today. Their menu is trimmed to those jobs plus **Items**. Their role's permissions still decide what they can do. Owners always see the full app. See [Crew screens](/help/crew-screens).

## Features you turn on
Items, places, stock changes, counts, labels and reports are always there. Four features are optional and switched on in **Settings › General** under **Features**: **Check-in & check-out**, **Purchase orders**, **Lots & expiry dates** and **Serial numbers**. A new organization starts with the ones its kind of business needs. Menus only show the features that are on, and turning one off deletes nothing. See [Setting up your organization](/help/setting-up).

## Find your way around
Menus only show what your role and your organization's features allow, so two people may see different lists.

### The sidebar and the tab bar
On a computer or a large tablet, the sidebar runs down the left. At the top are the organization's name (open it to switch) and **Search**. Then come **Home**, **Counts**, **Items**, **Locations**, any features that are on (**Check-outs**, **Purchase orders**), **Approvals** or **My requests** when approvals are in use, **Activity** and **Reports**. Businesses with frontline staff also get an entry for writing stock off, named in their own words (**Log waste**, for example), and businesses that use stock on jobs or services or restock vans get those screens too (**Use on a job**, **Restock vans**). At the bottom are **Notifications**, **Settings** (for anyone whose role includes a settings section, like managing people, importing or vendors; it opens on the first one they can use), **Help**, **Send feedback** and your name, which opens your account.

On a phone, a tab bar sits at the bottom: **Home**, **Items**, the round **Scan** button in the middle, **Counts** and **More**.

![Magpie on a phone, with the tab bar at the bottom: Home, Items, the round Scan button, Counts and More](overview-home-phone "Home on a phone")

### Home
Home is where the day starts. It greets you, with **Add item** at the top for people who can add items. Then, under **What do you need to do?**, big buttons for the jobs your role can do: **Count** (or **Continue counting** when you're part of a count under way), **Move**, **Receive** and **Use stock**, with smaller buttons underneath for **Scan** and the rest, such as **Damaged or lost** and **Update stock**. Finding an item is **Search**, in the menu.

Below them:

- **Needs you**: what's waiting on you, each with how long it has waited. Counts ready for you to review, counts left open a week or more or past their due date, stock changes and purchase orders waiting for your approval (not your own, unless self-approval is on), purchase orders not sent yet, late deliveries and overdue check-outs, and how many items are low or out and not already on order. The magpie says how many there are. Choose one to open it; **Order what's low** starts ordering when purchase orders are on.
- **Stock health**: every item in one group, **Healthy**, **Low**, **Out of stock**, **On order** (with purchase orders on), **Out, not stocked** or **No minimum set**, with a line saying what they add up to. Before any item has a minimum, it offers **Set minimums** instead. Tap a group to see its items. See [Minimums and reordering](/help/reordering).
- **Items**, and **Inventory value** if you can see costs (or **Locations** if you can't).

How counting is going (the last count and its accuracy, **Count freshness** and the next scheduled count) is on **Counts**. The latest stock changes are on **Activity**. Your starred items are under **Filter › Only my favorites** on **Items**, and **Search** lists them, with the items you opened lately, before you type.

Until your first count is done, Home leads with starting one. A short **Getting set up** list (add your places, add your items or import a list, invite someone, print labels) stays until each step is done or skipped. See [Your first count](/help/getting-started).

![Home on a computer: the big job buttons, Needs you, and Stock health](overview-home "Home")

### Notifications and alerts
**Notifications** has two tabs. **For you** holds what's addressed to you: assignments, approvals and alerts you follow. **Needs attention** lists every open alert in the organization, grouped by kind and, for low and out of stock, by vendor, most serious first: lots expiring or expired, low and out of stock, overdue check-outs, maintenance due, and counts overdue or ready for review. Each group can be ordered, moved or dismissed at once. See [Notifications and alerts](/help/notifications).

### Search
**Search** finds items by name, SKU, barcode, serial number, the vendor's part number or other part numbers, and also finds places and categories by name. On a computer, press **/** to jump to it from anywhere. When what you type is exactly one item's barcode or serial number, an **Exact match** banner links straight to it. If nothing matches and you can add items, **Add “…” as a new item** starts one with that name. See [Finding items](/help/finding-items).

### Scan
The round **Scan** button on a phone, the **Scan** button on Home and the scan button beside the search box all open the **Scan** page, its camera on, which shows what a code is. On a counting screen, a scan counts instead, and the stock screens have their own scanner. A code Magpie doesn't know changes nothing; people who can add items get **Create an item with this barcode**. A hand-held scanner works anywhere without opening anything. See [Scanning barcodes](/help/scanning).

### More
On a phone, **More** opens everything that isn't a tab: **Search**, the rest of the menu, **Settings**, **Notifications**, **Help**, **Send feedback** and **Your account**. The organization's name is at the top, with **Switch** beside it.

![The More sheet on a phone: the organization at the top with Switch, then Search, Locations, Check-outs, Purchase orders, Approvals, Activity, Damaged or lost and Reports, then Settings, Notifications, Help and Your account](overview-more-phone "More")
