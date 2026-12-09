---
title: "Units and packs"
summary: "Choose what each item is counted in, add your own units, and count, scan and order in cases and boxes while stock stays in single units."
chapter: items
position: 5
learn:
  - What a unit of measure is, and how to add your own with the decimal places it needs.
  - When to use a unit and when to use a pack.
  - How to add packs to an item, put barcodes on them, and count in them.
  - How packs carry through to what to reorder and purchase orders.
keywords: [unit, unit of measure, uom, each, ea, kilogram, kg, pound, litre, liter, metre, meter, foot, gallon, decimal, fraction, pack, case, box, carton, bag, pallet, inner, case quantity, pack size, units per case, count type, count in cases, order in cases]
audience: managers
---
Every item is counted in one unit, like *each*, *kilograms* or *metres*. Stock, minimums, costs and counts are all kept in that unit. A **pack** is how the item comes packaged, like a *case of 12*. Packs let you count, scan and order in cases without changing the unit: stock is always kept in single units.

## Units of measure
An item's unit is the smallest amount you'd count: a roll, a can, a jug, a kilogram. It's set in **Counted in** under **More details** on the item form. Items with nothing chosen are counted in **Each (ea)**.

The unit's abbreviation shows next to quantities everywhere: *48 ea*, *12.5 kg*.

> Warning: **Counted in** can't be changed once stock has been recorded for the item, because every past quantity was recorded in the old unit. Choose it when you add the item.

### The units you start with
Every new organization starts with six units:

| Unit | Abbreviation | Decimals allowed |
|---|---|---|
| Each | ea | 0 |
| Foot | ft | 2 |
| Kilogram | kg | 3 |
| Liter | L | 2 |
| Meter | m | 2 |
| Pound | lb | 2 |

You can rename these, for example to *Litre* and *Metre*, or change their decimals.

### Add or change a unit
Owners and admins manage units in **Settings › Units of measure**. The list shows each unit's abbreviation, its decimals and how many items use it.

![Settings › Units of measure, listing each unit with its abbreviation, decimals and how many items use it](units-list "Settings › Units of measure")

Click **Add unit** and fill in:

- **Name**: like *Gallon* or *Roll*.
- **Abbreviation**: what shows beside quantities, like *gal*.
- **Decimals allowed**: 0 to 4.

Click **Save**. **Edit** changes any of the three. **Delete** appears only for units no item uses.

An import matches the file's units to yours, including common ways of writing them (*pcs* and *ea* are **Each**, *gal* is **Gallon**). A unit you don't have yet is listed under **New units** in the preview, and added counted in whole numbers unless the file has fractions of it. See [Importing from a spreadsheet](/help/importing#units-and-packs-in-the-file).

### Decimal places
**Decimals allowed** decides how precise quantities can be. A unit with 0 takes whole numbers only, so nobody records 2.5 hammers. A unit with 3 takes amounts like 1.255 kg.

Magpie refuses a stock change or count with more decimals than the unit allows, and says why: *counted in whole numbers*, or *allows up to 2 decimal places*. The **+** and **−** buttons on **Update stock** step by the smallest amount the unit allows.

## Units or packs?
Use a **unit** for what you count. Use a **pack** for how it arrives or how you buy it.

- Gloves you hand out in pairs but buy by the box of 12: counted in **Each**, with a *Box* pack of 12.
- Screws you only ever track by the whole box and never count loose: add a *Box* unit and count them in boxes.
- Wire you cut to length and buy on 75 m reels: counted in **Meter**, with a *Reel* pack of 75.

If you'd ever count it loose, make the loose thing the unit and the box a pack.

## Packs on an item
A pack has a name and how many units are in it: *Case* of 12, *Bag* of 25, *Pallet* of 960. An item can have several packs. People who can edit items manage them.

### Add a pack
There are two places to add one:

- **When you add the item**: open **Comes in cases, boxes or packs?** and fill in **Pack name** and **How many in one**. Tick **The quantity above is in these packs** if the starting quantity you typed is in packs: 4 cases of 12 is kept as 48.
- **On the item page**: in the **Packs** box, type a name (*Case, box…*) and the number of units in it, tick **Order in this pack** if purchase orders should use it, and click **Add**.

A pack can't hold exactly 1 unit, since that's the item itself, and its size must fit the unit's decimals. Each pack on an item needs its own name.

To change a pack's size, remove it with the **×** and add it again. Removing a pack doesn't change stock. Its barcodes then count one unit at a time.

![The Packs box on an item page, with a 20 L pail marked For orders, a 205 L drum, and the form to add another pack](packs-item "An item's Packs")

When stock fills at least one of the item's largest pack, the item page shows it in that pack too: *= 7 bags of 25 + 17 ea*.

### Pack barcodes
A case often has its own barcode, different from the one on each unit inside. To add it, go to the **Barcodes** box on the item page, choose the pack in **The next barcode is on:**, then scan or type the barcode and click **Add**. The barcode shows the pack's name beside it.

In a count, scanning a pack's barcode counts the whole pack: a case of 12 adds 12 each time it's scanned (times the **Each scan counts** number, if you've changed it). Anywhere else, scanning a pack barcode finds the item, the same as any other barcode.

### Count in packs
On a count line for an item with packs, click **Count in packs**. Enter how many of each pack you counted and any loose units in **Loose**, and Magpie shows the total. Click **Set count**: 3 cases of 12 and 2 loose count as 38. Items tracked by serial number are counted unit by unit instead. See [Counting your inventory](/help/counting).

### Order in packs
One pack per item can be the one used for orders. It shows **For orders** in the **Packs** box. Click **Use for orders** under another pack to switch, or **Order singly** to go back to ordering single units.

With an ordering pack:

- **What to reorder** shows each suggestion in whole packs as well, like *4 cases*, and the draft orders it makes order whole packs, priced per pack. See [Reordering](/help/reordering).
- On a purchase order, choosing the item fills in **Per package** with the pack's size. The line's **Quantity** is then in packs and its **Unit cost** is per pack.
- When the order arrives, Magpie multiplies what you receive by the pack size, so 3 cases of 12 adds 36 to stock. See [Purchase orders](/help/purchase-orders).

You can change **Per package** on any purchase order line, with or without a pack set up.

### Packs in imports
An import can set an item's pack with a **Pack name (e.g. Case)** column and a **Units per pack** column. A pack named *Each*, or with 1 in it, is skipped. A unit like *sleeve* or *case* on a row that says how many are in it (*12oz hot cups (sleeve of 50)*) becomes a pack too, and the item is counted one by one. See [Importing from a spreadsheet](/help/importing#units-and-packs-in-the-file).
