---
title: "Sizes and colours"
summary: "Add a product in every size and colour at once, see its stock as a grid, type stock straight into the grid, and import variants from Shopify."
chapter: items
position: 6
learn:
  - How to make every size and colour of a product in one step, with their names and SKUs.
  - How to read the stock grid for everywhere or one place.
  - How to type stock into the grid, and what gets recorded.
  - How to add a new size or colour later, rename a product, or import one.
keywords: [size, colour, color, variant, variation, option, matrix, grid, size run, style, handle, product, apparel, clothing, shoes, width, sku, shopify]
audience: managers
---
A product that comes in sizes or colours is a set of ordinary items, one for each combination, grouped as one product. Each one, like *Classic tee – M / Black*, has its own SKU, barcodes, stock, minimum and count lines. The product ties them together so you can make them in one go and see their stock side by side.

## Make every size and colour at once
Go to **Items › Add item** and click **Comes in sizes or colours? Add them all at once**. This opens **Add with sizes or colours**. People who can edit items can use it.

1. Give the product a **Name**, like *Classic tee*. Each product needs its own name.
2. Optionally, type a **SKU start (optional)**, like *TEE*. Each item then gets its own SKU built from it.
3. Fill in the options. **Option 1** starts as *Size* and **Option 2** as *Colour*; rename them if you need to. In **Its values, separated by commas**, list the values: *S, M, L, XL* and *Black, White, Navy*.
4. Need a third, like shoe widths? Open **A third option?**. Leave any option empty if it doesn't apply.
5. Under **The same for all of them**, choose a **Folder**, **Category** and **Vendor**, and type a **Minimum for each**, **Cost each** and **Selling price** if you know them.
6. Click **Make them**.

Magpie makes one item for every combination: four sizes in three colours is 12 items. You can make up to 200 at once, with up to three options.

![The Add with sizes or colours form with Size and Colour options filled in and the shared details below](sizes-new "Items › Add item › Add them all at once")

Next you land on the product's grid, ready to type in what you have (see [Type stock into the grid](#type-stock-into-the-grid)). You can also skip that and count them later.

**Cost each** is only shown to people who can see costs.

### Names and SKUs
Each item is named after the product and its values, in the order of the options: *Classic tee – M / Black*. With a SKU start, its SKU adds each value in capitals, letters and digits only, up to six characters each: *TEE-M-BLACK*.

Each item is a normal item from then on. Add its barcode, photo or a different minimum on its own page. See [Adding and editing items](/help/adding-items).

## The stock grid
A product's grid shows the stock of every item as a table. With two options, the first runs down the side and the second across the top: sizes down, colours across. With three, the first two are combined down the side, like *M / Wide*. Each row and column has a **Total**.

To open it, go to any of the product's items and click **See the grid**.

![The Classic tee grid, sizes down and colours across, with totals for each row and column](sizes-grid "A product's stock grid")

**Where** chooses what the numbers cover: **Everywhere you can see**, or one place, including the places inside it. Click any number to open that item. A dash means that combination doesn't exist. Archived items are left out.

## Type stock into the grid
Click **Type in stock** to turn the grid into boxes for one place. People who can update stock at that place can do this.

1. Choose the **Place**. Magpie starts with the place where most of this product already is. The numbers are for that exact place, not the places inside it.
2. Change the numbers to what's there. Numbers you don't change stay as they are.
3. Click **Save numbers**.

Each number you change is saved as a correction at that place, the same as **Set to** on **Update stock**, with the note *Entered on the size grid*, so it shows in each item's history and in [Activity](/help/activity). If stock changes need approval in your organization, those changes wait for approval like any other.

![The grid in typing mode for the Stockroom, with a box for each size and colour](sizes-grid-edit "Type in stock")

> Note: Items tracked by lot or serial number can't be typed in here; their cells stay as numbers. Add their stock on **Update stock**, where you give the lot or serial numbers. See [Lots, expiry dates and serial numbers](/help/lots-and-serials).

## Add a new size or colour
New size arrived? Under the grid, people who can edit items see a form headed with the product's options, like **Add a size or colour**.

1. Choose the **Option**, like *Size*.
2. Type the **New values, separated by commas**, like *XXL*.
3. Click **Add**.

Magpie makes one item for each new value with every existing value of the other options: *XXL* in Black, White and Navy. The new items copy the details of the product's first item: folder, category, unit, vendor, type, cost, price, minimum, usual reorder amount and description. If the first item's SKU follows the pattern, the new ones do too. Values that are already there are skipped.

## Rename the product
Click **Rename** at the top of the grid, change the **Name** and click **Save**. Each item is renamed to match: *Tee – M / Black* becomes *Classic tee – M / Black*.

## On each item's page
Every item in a product shows the others on its page, under a heading with the option names, like **Size and Colour**. Each one is listed with its stock, the current one highlighted, so you can jump between them. **See the grid** opens the grid.

## Import sizes and colours
An import can make products too. A column that names the product groups its rows: **Handle**, **Style**, **Parent SKU** and similar headings are matched automatically. The product takes its name from the first row's name. Each row then gives its values, either in option name and value columns (**Option1 Name**, **Option1 Value** and so on) or in **Size** and **Colour** columns.

A Shopify product export works as it is: *Handle* groups the rows, and a *Default Title* value, which Shopify uses for products with no options, is ignored. See [Importing your items](/help/importing).
