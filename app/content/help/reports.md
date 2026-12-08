---
title: "Reports and exports"
summary: "Answer questions about your stock, save the views you use, and download your data."
chapter: reports
position: 1
learn:
  - What each report answers, and which filters it has.
  - How to filter a report and save the view for yourself or your team.
  - How CSV, Excel and PDF downloads work, including big ones.
  - How to export everything (every record, photo and file) in one ZIP file.
  - What decides who can see reports, costs and exports.
keywords: [report, reports, export, csv, excel, xlsx, pdf, valuation, inventory value, stock value, history, usage, consumption, dead stock, slow moving, waste, shrinkage, write-off, accuracy, variance, analytics, download, backup, saved view, filter]
audience: managers
---
**Reports** turns the record of every stock change into answers: what you have and what it's worth, what moved, what was used or thrown out, and how accurate your counts are. Every report can be filtered, saved and downloaded.

## Open a report
Choose **Reports** in the sidebar (on a phone, it's under **More**). Reports are grouped under **Inventory**, **Activity**, **Counts**, **Purchasing** and **Equipment**. Choose one to open it.

The screen shows the first 100 rows, and the line above the table says how many there are in all, like "Showing the first 100 of 2,345 rows. Export to see everything." Downloads always include every row. Columns with nothing in them on screen are left out to save room, and the same line names them; downloads keep them.

Names in the table are links: choose an item, count or order to open it.

![The Reports page: the six most used reports, then the purchase order and check-out reports, and More reports folded at the bottom, with Past exports and Export everything at the top](reports-index "Reports")

The page lists the six reports most teams use first: **Inventory summary**, **Low stock**, **Count accuracy**, **Stock movements**, **Usage and dead stock** and the **Audit log**. Reports about purchase orders and check-outs follow when those are turned on, and the rest are under **More reports**.

## Every report
| Report | What it answers | Filters |
|---|---|---|
| **Inventory summary** | How many of each item you have, its minimum, and what it's worth. | Location, category, tag, vendor |
| **Inventory valuation** | What your stock is worth in each location, by top-level category (quantity × cost). | Location, category |
| **Low stock** | Which items are at or below a minimum, and how many to reorder. | Location, category, vendor, tag |
| **Locations** | What's in each location, counting the places inside it, what it's worth, and when it was last counted. | Location |
| **Stock movements** | Every change to a quantity: who, what, where, why and when. | Dates, location, item, person, reason, category, tag |
| **Transfers** | What was moved from one location to another, and by whom. | Dates, location, item, person |
| **User activity** | How many stock changes, count entries and other actions each person made, and when they were last active. | Dates, person |
| **Audit log** | Every change outside stock, one line each: edits to items, places and settings, people and roles, orders, approvals, imports and exports, with who, when, what changed and the device it came from. | Dates, person, about |
| **Usage and dead stock** | What was used where over a period, or what's on hand that wasn't used at all. | Dates, show, location, category, vendor, tag, job reference |
| **Waste and write-offs** | What was thrown out, damaged or lost, why, by whom and what it cost. | Dates, why, location, item, person, category |
| **Count differences** | Every adjustment a completed count made, and who approved it. | Dates, location, count |
| **Count accuracy** | How accurate your records were at each completed count, and what each count changed. | Dates |
| **Accuracy trend** | How accuracy changes month by month or week by week, for each site or top-level category. | Dates, compare, columns, location, category |
| **Purchase orders** | Orders by vendor and status, with totals and lines that arrived short. | Dates, vendor, status |
| **Check-outs and returns** | Who borrowed what, when it was due, what came back and what was lost. | Dates, item, status |

### Low stock
Each row is an item at or below a minimum. An item's own minimum covers all your stock, so its row says **All locations**. A location's minimum covers stock in that place and the places inside it, so its row names the location. Filtering to one location leaves out the all-locations minimums. The worst shortages come first.

**Reorder** suggests how many to order, from the usual reorder amount and how far below the minimum the stock is. If purchase orders are turned on and you can create them, **Order what's low** takes you straight to ordering. See [Minimums and reordering](/help/reordering).

### Usage and dead stock
Usage is stock removed as *Used or sold* (including stock used on a job or for a service, and sales imported from your till) and stock picked on pick lists. Moves, check-outs, damage and losses don't count as usage.

Each row is an item at a place, split by **Job reference** when stock was used with one (on **Use on a job** or a pick list). To see what went on one job, type its reference under **Job reference**: it finds any reference containing what you type, whatever the case.

With no dates picked, the report covers the last 30 days, and a line under the filters says so. Set **Show** to *Not used in the period (dead stock)* to see stock on hand that wasn't used at all in the period, most valuable first, with when each was last used. People who see costs also get the total value of that idle stock.

### Waste and write-offs
This report adds up everything written off: *Expired*, *Went bad*, *Spilled or dropped*, *Made wrong*, *Damaged* and *Lost*. Choose one under **Why** to see only that. Like usage, it covers the last 30 days unless you pick dates. The totals at the top show the value written off by reason, valued at the cost the stock left at. People who don't see costs get how many times each reason was logged instead.

### Audit log
Stock changes have their own record in **Activity** (see [Activity and history](/help/activity)). The **Audit log** is everything else, newest first: one line per change, with **When**, **Person**, **What** (like *Item updated* or *Purchase order approved*), **Record** (linked when it has its own page), **Details** (what changed, from and to) and **From** (the IP address and device it came from). Changes made by support staff while you'd allowed [support access](/help/support-access) show their name followed by *(support)*. Choose **About** to see one kind of record, such as *Item* or *Purchase order*. Lines in the audit log can't be edited or deleted.

![The Audit log report: a list of recent changes with when, who, what happened, the record, the details and where it came from](reports-audit-log "Reports › Audit log")

### Count reports
**Count differences** has one row per adjustment from a completed count. **Count accuracy** has one row per completed count: **Records right** is how many counted lines were within your tolerance or kept at the expected number, **Net change** is what the count changed in value, and **Total moved** adds up every change, up or down.

**Accuracy trend** shows that accuracy over time. **Compare** is *Sites* or *Categories* (your top-level categories, each with the categories inside it), and **Columns** is *Months* or *Weeks*. Without dates it covers the last 6 months or 12 weeks. Pick a **Location** to compare the places inside it. **Change** is the difference between the first and last period that had counts, in percentage points. See [Counting your inventory](/help/counting) for how tolerance works.

## Filter a report
Choose **Filters** to open them; a number next to the word says how many are set. Each change applies straight away. **Clear filters** puts everything back.

- **From** and **To** limit the dates. Reports without a default period cover everything recorded.
- **Location** includes every place inside the one you choose, and **Category** every category inside it.
- **Item** lets you search by name or SKU.
- The other filters (**Reason**, **Show**, **Why**, **Status**, **Compare**, **Columns**) depend on the report.

If you're limited to certain locations, reports that list stock or stock changes by place only include the places you can see.

## Save a view
When the filters are set the way you want, choose **Save this view** at the bottom of the filters, type a **Name** and choose **Save**. Tick **Share with the team** to let everyone who can see reports use it.

Saved views appear at the top of **Reports** under **Saved**; shared ones say *shared*. Opening one shows the report with its filters and its name as the title. Only the person who saved a view can remove it, with the **×** next to it. To change a saved view, save a new one and remove the old one.

> Tip: Leave the dates empty when you save a view of **Usage and dead stock** or **Waste and write-offs**. The view then always shows the last 30 days instead of a fixed period.

![A report with its filters open and the Save this view box showing a Name field and the Share with the team checkbox](reports-save-view "Save this view")

## Download a report
Choose **CSV**, **Excel** or **PDF** at the top of a report. The download uses the filters you've set and includes every row.

- **CSV** opens in any spreadsheet or accounting tool.
- **Excel** keeps numbers as numbers and money formatted as money, so totals and sorting work.
- **PDF** is a printable table with your organization's name and when it was made. It opens in a new tab and holds up to 5,000 rows; use CSV or Excel for more.

Reports with more than 2,000 rows are prepared in the background. Magpie takes you to **Exports** and sends you a notification when the file is ready. Find your files any time under **Reports › Past exports**: each shows **Download** when it's ready, *Preparing…* while it's being made, and *Expired* after 7 days, when the link stops working. You only see your own exports.

## Export everything
**Reports › Export everything** (or **Export everything** on the Exports page) makes one ZIP file with all of your organization's data:

- **inventory.xlsx**, an Excel workbook to read (its sheets are listed below).
- A **data** folder with a spreadsheet file (CSV) for every other kind of record: counts and their lines, purchase orders, receipts, pick lists, check-outs, kits, vendors, people, roles, settings, the audit log and the rest. **members.csv** says who each person in the other files is.
- A **files** folder with every photo and file uploaded: item photos and attachments, your logo and the spreadsheets you imported.

It leaves out only sign-in details, API tokens and webhook signing secrets. A **README.txt** inside explains how the files fit together.

The workbook has these sheets:

- **Items**: every item, including archived ones, with codes, barcodes, category (its full path), tags, unit, quantity, minimum, cost (for people who can see costs), price, vendor and your custom fields.
- **Stock**: the quantity in each location and lot, with expiry dates and when it was last counted.
- **Minimums by location**, **Serial numbers** and **Locations**.
- **Movements**: the full history of stock changes, with who, why and any note.

It's prepared in the background; you get a notification, and it stays under **Reports › Past exports** for 7 days. Use it as a backup, to move to another system, or before closing an organization (see [Organizations, ownership and your data](/help/organizations)).

Exporting everything needs a role that can see every place and costs, because it includes whole records. Anyone else who can export gets **Export inventory** instead: the workbook alone, following their role. Without **See costs and inventory value** it has no **Cost** column. Someone kept to certain places gets only those places: their stock, minimums, serial numbers, places and history, and each item's quantity at those places. People who can export everything can also choose **Inventory workbook only** on the Exports page.

## Who can see what
- **Reports**: people whose role lets them view reports. That's every built-in role except Crew.
- **User activity** and **Audit log**: people whose role lets them view the audit log and user activity (owners, admins and managers).
- **Downloads and Export everything**: people whose role lets them export data (owners, admins and managers). Export everything also needs every place and costs; otherwise it's the workbook of what they can see.
- **Costs and values**: people whose role lets them see costs and inventory value (owners, admins and managers). For everyone else, cost and value columns are left out, on screen and in downloads.

You can change any of this with your own roles. See [People, roles and permissions](/help/team-roles).
