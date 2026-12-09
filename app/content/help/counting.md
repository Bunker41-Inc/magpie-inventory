---
title: "Counting your inventory"
summary: "Run a count, count together by scan or by hand, review the differences, and update stock in one step."
chapter: counting
position: 1
learn:
  - How to start a count of everything, a place, a category, chosen items or what hasn't been counted lately.
  - How several people count together, by typing, scanning or counting in packs.
  - What happens to barcodes Magpie doesn't know yet.
  - How to review differences, ask for recounts and finish, and what that does to stock.
  - How Magpie tracks accuracy, count freshness and items often off, and turns a count into an order.
keywords: [count, counting, stock take, stocktake, stocktaking, physical inventory, inventory count, audit, cycle count, spot check, blind count, recount, review, variance, discrepancy, difference, shrinkage, unknown barcode, new code, first count, case, pack, box, freshness, last counted, accuracy, count sheet, often off, miscounted, problem items]
---
A count compares what's really on the shelves with what Magpie thinks is there. People count, someone who approves counts looks at the differences, and finishing the count updates stock in one step. Nothing changes stock until then.

A count moves through these states, shown as a badge on it:

| Status | What it means |
|---|---|
| **Draft** | Saved but not started. Nothing to count yet. |
| **Counting** | Started. Expected quantities were noted at the start, and people can count. |
| **In review** | Counting is done. Someone who approves counts decides the differences. |
| **Completed** | Finished. Stock was updated. |
| **Voided** | Cancelled. Stock wasn't changed. |

Who does what, with the built-in roles:

- **Start and manage counts** (new counts, schedules, renaming, cancelling): Owner, Admin and Manager.
- **Count**: Owner, Admin, Manager, Member and the frontline role on crew screens.
- **Review and finish**: Owner, Admin and Manager.

## Start a count
Go to **Counts** and choose **New count**. You can also start from a location's page with **Count here**, from an item's **More actions** menu with **Count this item**, or from **Start a count** on Home.

![The New count form with the six kinds of count and the Options section open, showing the name, due date, blind count and who's counting](counts-new "Counts › New count")

### Choose what to count
Under **What do you want to count?**, choose one:

- **Everything**: every item in every place, with how many lines that is. If it's more than 1,000, Magpie asks you to confirm, because stock can't be updated from the count until they're all checked.
- **A location**: tick one or more places. Each includes everything inside it.
- **A category**: tick one or more. A category includes the categories inside it.
- **Chosen items**: search for items and add them. Tick places above as well to count them only there. With exactly one place ticked, chosen items are listed even if there are none there yet (except items kept in lots).
- **Not counted lately**: stock that hasn't been counted in the number of days you enter (90 to start with), including stock that's never been counted.

A count lists each item in each place it's kept, where the stock isn't zero. Archived items and places are left out. An item found somewhere else while counting is added then (see below).

### Options
Open **Options** to set:

- **Name**: it starts as *Count –* and today's date.
- **Due date**: shown on the count. If the date passes before the count is finished, Magpie sends an overdue alert, to the people assigned if there are any.
- **Blind count**: counters don't see the expected quantity, so they count what's really there. People who review still see it. It starts ticked when anyone in your organization uses crew screens.
- **Who's counting?**: tick people to assign the count to them. Only they (and people who manage counts) can count it. Leave it empty so anyone who can count can help.
- **Instructions for counters**: shown at the top of the count.

Choose **Start counting** to begin now. Everyone assigned, or everyone who can count, gets a notification. **Save as draft** keeps it for later: open it and choose **Start counting** when you're ready. Starting is what notes the expected quantities, so start when people are about to count.

To count on a regular schedule, or a few items each day, see [Count schedules and cycle counts](/help/count-schedules).

## Count
Open the count from **Counts** (or **Continue counting** on Home). The progress card shows how many lines are counted, and the list shows what to count: the item, where it is, the lot, and the expected quantity unless it's a blind count.

There are two ways to count, and the switch at the top changes between them: **One at a time** shows one item at a time, and **List** shows them all. Phones and tablets start with one at a time and remember the one you chose. A computer always opens on the list, and **One at a time** is there when you want it.

**Counting at**, at the top, lets you show one place at a time, or **All locations in this count**. A count opens at the place you last counted at, in this count or the ones before it. Lines are listed in the order of your places, with what's still to count first. In the list, use **Find an item** to search, and **All**, **To count** and **Counted** to filter.

### One at a time
You see one item, where it is, and the expected quantity unless it's a blind count. Counting works like a hand tally clicker, with the number at the top and the buttons at the bottom where your thumb is: press the big **+1** for each one you see, and the number rolls up. The − knob takes one away. Drag the ribbed wheel sideways to count up or down one at a time, or use **+10** and **−10** for ten at a time. To enter the number instead, tap the number or the keyboard button beside **+1**. Then choose **Next item**. Items come in the order of your places, so you walk the shelves once.

Each press gives a small buzz on phones that have one. The speaker button beside **One at a time** and **List** turns a click sound on or off; it starts off, and each phone or computer remembers your choice.

- **None here** counts the item as zero and goes on. **Skip for now** leaves it to count later.
- **Back** goes to the item before, to put a count right.
- If the item comes in packs, slide the switch to the pack (for example **Box (12 ea)**): **+1 Box** then adds 12. Under the counter it shows the total in packs, such as *3 × Box + 2 loose*.
- At the end of the list, Magpie says how many you skipped and takes you back to them, or you choose **Done counting**.
- Scanning a barcode goes straight to that item and counts it.

### Scan with the counter
At the top of the counter, behind a shutter, is a camera window. Tap it, or press **SCAN** at the bottom of the counter, to open the scanner.

- Aim so the red line crosses the barcode, then press **SCAN** or tap the picture. One press reads one code: nothing is read until you press, so the camera never counts what drifts past it. In the iPhone app the volume buttons press **SCAN** too (and Camera Control on iPhone 16), and so does the app's **Scan** tab while you're counting.
- A read turns the window green and counts one (a pack's barcode counts the whole pack), and the counter goes to that item. Scan it again to count another, or tap **+1** for the rest: scan one, click the others.
- Every scan is saved straight away. While the scanner is open, **Next** sits beside **SCAN**, and it only moves you on to the next item to count.
- Under the window, the last scan shows what it came to and whether it's saved: **Saving**, **✓ Saved**, **On phone** with no connection (it's sent when you're back online), or **New code** for a barcode that isn't in the count. Tap it to go back to that item. **Undo** takes that scan back off and returns to the item you were on.
- Amber means it wasn't counted: a barcode Magpie doesn't know yet (it's kept, to name later), or one it couldn't place.
- With **All locations in this count**, a scan counts the item wherever it is in the count. If it's in more than one place, it counts it at the place of the item you're on. A barcode Magpie doesn't know is kept without a place, and naming it asks **Where was it?**
- With the scanner open, the counter makes room for the camera: ten at a time is under the keyboard button. Close the scanner with the × in the window.

![The counter with its scanner open: a label under the red line in the camera window, the number below it, +1, and SCAN with Next beside it](counts-scanner-phone "Counts › Scan with the counter")

![Counting on a phone, one item at a time: the item and where it is, a thin bar for the count's progress, then the tally clicker with the scanner's shutter at the top, the number in digit wheels, +1 at the bottom and SCAN under it](counts-counting-phone "Counts › Spot check")

Every tap is saved as you go, and works without a connection too.

### Type what you see
In the list, type the number on each line, or use − and +. Typing a number sets the line to that number; − and + add or take away one. Press Enter to go to the next line. Everything saves as you go, and the status at the top says **Saved**. A tick shows on each counted line.

If a number you type is far off what was expected, Magpie asks, such as *That's a lot more than the 2 ea expected — right?* It's saved all the same: type it again if it was a slip, or carry on if it's right. On a blind count it never asks, because that would give the expected number away; the line is marked **A lot more than expected: worth a recount** (or fewer) for whoever reviews the count instead. The same goes for a number typed in **One at a time**.

### Scan
In the list, open **Have barcodes? Scan them**, set **Each scan counts** (1 to start with), and choose **Scan to count**: the scanner at the top of the list opens its camera. Each press of **SCAN** adds that many to the item's line at the place you're counting; the list jumps to the line and marks it, and the strip under the scanner says what was counted, with Undo. A hand scanner or the **Scan** button in the tab bar counts too. One at a time, the counter has its own scanner (above).

- In a count of several places, a scan counts the item where it is in the count. Choose **Counting at** to keep scans to one place, or scan a location's label to switch to that place. A new barcode scanned with **All locations in this count** is kept to name, and you say where it was when you name it.
- An item found at a place where it wasn't expected is added to the count as a new line, marked *found during count*, as long as that place and item are part of the count. Otherwise Magpie says it isn't part of this count.
- Items with serial numbers are counted by scanning each serial number, so Magpie knows which units are there. Each one counts once, however many times it's scanned.
- If an item has several lots at the place, or is tracked by lot and has no line there yet, Magpie asks which lot it is. Choose one of the lots it lists or type the lot number, check **How many**, and choose **Count it**.

### Lots
Each lot with stock at a place has its own line, so type each lot's count on its line. If you find a lot that isn't on the list at that place, choose **Another lot here** under any line for that item. Enter the **Lot number**, **How many**, and, for a lot that's new to Magpie, its **Expires** date if you have it, then choose **Count it**. The lot gets its own line, marked *found during count*. A new lot is added to the item straight away, but its stock only arrives when the count is finished.

### Count in packs
If an item comes in packs, such as a *Case* of 12 (set on the item's page under **Packs**; see [Units and packs](/help/units-and-packs)), tap **Count in packs** on its line. Enter the full packs and any loose ones and choose **Set count**: 3 cases and 2 loose count as 38. A barcode printed on the case counts the whole case each time you scan it. Stock is always kept in single units.

### Count together
Several people can count the same count at once, on phones, tablets or computers. Each person's counts appear for everyone straight away, and the count keeps who counted each line. If two people count the same line, a typed number replaces what was there, and scans and − / + add to it.

Stock can keep moving while you count. Deliveries, moves and use are taken into account at review, so a legitimate change isn't overwritten by an older count.

You can keep counting without a connection; see [Counting without a connection](/help/counting-offline).

## Barcodes you haven't added yet
A scanned barcode that doesn't match any item isn't guessed. It's saved with what was counted and where, and listed under **New codes found**. Someone whose role lets them create items can:

- type what it is in **What is it?** and choose **Add item**, which creates the item with that barcode;
- or open **Link to an existing item, or ignore** and choose **Link** to add the barcode to an item you already have, or **Ignore** to count nothing for it.

Everything scanned for that code is counted, so nobody scans it again. You can do this while counting or during review. Codes that aren't named before the count is completed aren't counted.

So a first count can start with an empty item list: scan everything where it sits and name the new codes as you go.

## Finish counting
When the list is done, choose **Done counting**. If lines aren't counted yet, Magpie says how many and asks whether to go on. It works without a connection too: see [Counting without a connection](/help/counting-offline#finishing-the-count).

Magpie then shows how many items you counted and how long it took (such as *3 h 40 min*). If you're allowed to see expected quantities, it also shows how many of the items you counted **Didn't match**, and lists them in plain words: *counted 8, expected 10*. Differences in what others counted are noted under the list, and all of them are on the review screen.

- If you can review counts, choose **Check the differences** to go on.
- If not, the count goes **In review** and the people who approve counts are told it's ready. On a blind count you don't see the differences.

## Review and finish
The review screen shows how many lines were counted, how many differ, how many **Need a decision**, and the value of the differences (for people who can see costs). Lines are compared with what was expected when each one was counted: the quantity at the start, plus anything that moved before it was counted.

![The review screen for a count in progress, with counted, differences and a list of lines showing expected, counted and the difference](counts-review "Counts › Review")

### Decide each difference
A line needs a decision when its difference is bigger than the amount your organization ignores, or when stock moved while it was being counted. For each one, choose **Use count**, or keep the expected number (the button says it, like **Keep 40**). **Use all counts** at the top decides every remaining line at once. You can also tick lines and choose **Use count** or **Keep expected** to decide only those.

Smaller differences don't need a decision: they're applied when you finish. Owners and admins set the amount in **Settings › General** under **Stock rules**, as **Count differences to ignore (units)**.

The tabs show **To decide**, **Differences**, **Not counted** and **All**.

Lines far off what was expected (at least 5 off, and three times as many or a third as many) say **A lot more than expected: worth a recount**, or fewer. On a blind count that's the only sign the counter got: they weren't asked as they typed.

### Ask for a recount
Tick the lines that look wrong, add a **Note for counters (optional)**, and choose **Recount**. Those lines go back to the counters marked *recount*, with their earlier count cleared, and the count goes back to **Counting** until they're done. You can do this while people are still counting, too.

### Finish and update stock
Once every difference has a decision, choose **Finish and update stock**. If some lines weren't counted, choose what happens to them first:

- **Leave their stock as it is**: they'll be counted another time.
- **Set them to zero**: they weren't found.

Add a note if you like and confirm. Finishing can't be undone. Magpie then:

- changes stock by each difference you chose to use, in one entry in **Activity** with the type **Count adjustment**. It changes stock by the difference, not to the counted number, so anything that moved after a line was counted stays;
- for items with serial numbers, marks units that should have been there but weren't scanned as lost, and puts scanned units that weren't in stock back in stock there;
- notes each counted place as counted today, for count freshness;
- records the count's accuracy.

The completed count says who finished it and links to **See the stock changes**. If applying a line would take stock below zero because it moved after being counted, Magpie stops and asks you to recount that line.

## Cancel or change a count
From the count's **More actions** menu, people who manage counts can:

- **Rename or set due date**: change the name, due date and instructions. A draft can be deleted there with **Delete draft**.
- **Cancel this count…**: give a reason and choose **Cancel this count**. It stops the count for everyone, and nothing counted changes stock.

Finished and cancelled counts move to **History** on the **Counts** page.

## Download the count
On the counting screen, **More actions** has **Download CSV** and **Printable count sheet**; the review screen has **CSV** and **PDF**. While counting, the PDF is a sheet to write on, with an empty **Counted** column. After counting it shows what was counted and the differences. For a blind count, the sheet leaves out expected quantities. Downloads are for people whose role lets them view reports.

## Accuracy
Each completed count records how accurate your records were: the share of counted lines that matched what was expected, either exactly, within the amount you ignore, or because the reviewer kept the expected number. It shows on the completed count (for example *147 of 150 matched what was expected*), next to each count in **History**, and on Home's **Counting** card.

The **Trend** view of **Reports › Count accuracy and differences** shows it month by month for each site, or by top-level category, so you can see where it's getting better. See [Reports and exports](/help/reports).

![A completed count showing its accuracy, how many lines changed stock and the net change in value](counts-completed "Counts › Completed count")

## Often off
Some items keep disagreeing with the record: easy to miscount, used without being recorded, or stored in two places. Magpie flags an item as **Often off** when its record was wrong (as accuracy counts it) in 3 of its last 4 counts, or in 2 whose differences add up to 250 or more at its cost. Only counts completed in the last year count.

- The item's page says so under its stock: *Often off: 3 of the last 4 counts*, with how much money it was off by in all (for people who see costs) and **Count it again**.
- **Counts** lists them under **Often off**, worst first, for people who manage or approve counts. **Spot check these now** starts a count of just those items, blind if anyone uses crew screens. **Count them every week** adds them to a weekly schedule named *Often off*, made the first time and added to after (see [Count schedules and cycle counts](/help/count-schedules)).
- The same list shows **Places** where a third or more of the lines counted in their last 4 counts were off (3 at least), with **Count it**.
- On a count's review, their lines say *Often off in its last counts*.

![The Often off list on Counts: four items with how many of their last counts were off and the money they were off by in all, Spot check these now and Count them every week, and a shelf under Places with 3 of 8 lines off and Count it](counts-often-off "Counts › Often off")

The flag never shows what was expected, so it's safe for counters to see. On a blind count's review, only people who approve counts see it.

## Count freshness
After your first completed count, **Counts** shows **Count freshness**, under **How counting is going**: how many items were counted in the last 7 days, 8–30 days ago, 31–90 days ago, over 90 days ago, or never. An item is as fresh as the least recently counted place it's kept. Tap a group to see those items; **Items › Filter › Last counted** does the same. People who manage counts can choose **Count these** to start a count of everything not counted in 90 days.

## From a count to an order
When a count is completed and you use purchase orders, its review screen has **Order what's low** with **What to order**. It lists what the count covered that's at or below a minimum, after what's already on order, grouped by vendor with what was counted, the minimum and how many to order. Spare stock elsewhere is suggested as moves first (see [Every site at once](/help/every-site)); **Show everything as a purchase** skips them.

Tick the lines you want and choose **Create draft orders**: one draft per vendor and delivery place, linked to the count. Items without a vendor show **Set a vendor**. This needs a role that can create purchase orders. See [Purchase orders and receiving](/help/purchase-orders).
