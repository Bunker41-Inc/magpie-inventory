---
title: "Checking tools in and out"
summary: "Lend tools and equipment to people, know who has what, and see what's overdue."
chapter: checkouts
position: 1
learn:
  - How to check a tool or a quantity of stock out to a person, with an optional due date.
  - How to check it back in, all at once or a part at a time, and record its condition or a loss.
  - What happens to stock and serial numbers when something goes out and comes back.
  - When Magpie tells you something is overdue, and who hears about it.
  - How to keep a list of the people you lend to, including contractors.
keywords: [checkout, check out, check-out, check in, check-in, return, borrow, lend, loan, overdue, due date, due back, tool crib, tool tracking, equipment, asset tracking, custody, contractor, lost tool, condition, who has it]
features: [checkouts]
---
Check-outs are for things that leave the shelf and are expected back: tools, meters, ladders, radios, loaner equipment. Magpie records who took each one, where it came from and when it's due, and keeps it on the list until it's returned or written off as lost.

## Turn on check-outs
Check-outs are an optional feature. Owners and admins turn them on in **Settings › General**: under **Features**, tick **Check-in & check-out** and choose **Save settings**. **Check-outs** then appears in the menu. Turning the feature off later hides the screens but deletes nothing.

People whose role lets them check items in and out can check things out, check them in and add people to lend to. The built-in Owner, Admin, Manager and Member roles can, and so can the frontline role on crew screens. Everyone else in your organization can see the list. See [People, roles and permissions](/help/team-roles).

## The Check-outs list
**Check-outs** shows who has what, with three tabs:

- **Out**: everything still out, soonest due first. Items with no due date come last.
- **Overdue**: what's past its due date, the longest overdue first.
- **Returned**: what's come back, most recent first. Items reported lost are listed here too.

Each row shows the item (with its serial number, if it has one), when it's due, who has it and how many are still out. Type in the search box above the list to find a check-out by the item, the person or the serial number, on any tab. The due date turns red once it has passed, and the badge says **Checked out**, **Partly returned**, **Overdue**, **Returned** or **Lost**. The number next to **Check-outs** in the menu is how many are overdue.

![The Check-outs list on the Out tab, with tools out to mechanics and contractors, several due dates shown in red as overdue](checkouts-list "Check-outs")

## Check something out
Choose **Check out** at the top of **Check-outs**. Scan the item's barcode with the scanner at the top (press **SCAN** to open the camera, then again to read the code), or, with no camera, type its name, SKU, part number or barcode in the search box and tap it in the results. You can also start from **Check out** on the page of a tool or an item with serial numbers, while there's some in stock, or from the **Check out a tool** button on [crew screens](/help/crew-screens).

The form shows the item and how many are available. **Change** picks a different item. Then fill in:

- **Who's taking it?**: anyone on your team (under **Team**), someone you've lent to before (under **Other people**), or **Someone new…**, which asks for their name and adds them to your people list. Nobody is chosen at first. Above the list, **Usually** offers up to three people who took this item most often in the last 180 days: tap a name to choose them. You're never one of them. Choose yourself and the form says *That's you*, in case you meant someone else.
- **From**: the place it's leaving, with how many are there. Only places that have the item, and that you can see, are listed. It starts where you last took this item from if there's still some there, otherwise where most of it is.
- **Lot**: for an item tracked by lot, which batch is going out. It starts on the one that expires first at that place. See [Lots, expiry dates and serial numbers](/help/lots-and-serials).
- **Serial number** or **Quantity**: for an item with serial numbers, choose the serial number on the one you're handing over; one goes out at a time. For anything else, enter how many, or use − and +.
- **Due back**: the date and time it should be back. It starts at the end of the day a week from today. Change it, or clear it for no due date.
- **Condition**: how it was when it left: **New**, **Good**, **Fair**, **Poor** or **Damaged**. Optional.
- **Notes**: anything worth knowing, such as what it's for.

Choose **Check out**. The stock leaves the **From** place straight away and the check-out page opens. If the item isn't in stock anywhere you can check out from, the form says **Nothing available** instead.

![The Check out form for a digital multimeter, with who's taking it and the person who usually borrows it, the tool crib as the place it comes from, a serial number to choose and the due date](checkouts-new "Check-outs › Check out")

### What gets recorded
A check-out is a stock change with the reason **Checked out**, so it appears in [Activity](/help/activity) and in the item's history with who did it and who has it now. On-hand stock at the **From** place goes down by what went out. A serial number shows as checked out until it comes back.

Each check-out has its own page with the item, who has it, who checked it out and when, where it came from, the quantity, the due date, the condition when it left and your notes. Its **Returns** panel lists each time some came back.

Checked out the wrong thing, or to the wrong person? The message after **Check out** offers **Undo** for 30 seconds, to the person who checked it out. Undoing puts the stock back where it came from, and the check-out is marked **Undone**: it's no longer out, and it isn't listed as returned. Once anything has come back, check it in instead. See [Undo a change](/help/updating-stock#undo-a-change).

## Check it back in
Open the check-out from the list (or from the person's page) and choose **Check in**. The screen shows who it's coming back from and how many are still out.

1. Under **What happened?**, choose **Returned**, or **Lost or not coming back**.
2. **Quantity**: how many. It starts at everything still out. Enter less to return part now and the rest later. Items with serial numbers come back one at a time, so there's no quantity.
3. **Back to**: the place it's going. It starts at the place it came from, but you can return it anywhere you have access to.
4. **Condition**: how it came back. Optional.
5. **Notes**: optional.
6. Choose **Check in**.

![The Check in screen for a pair of wheel chocks with one still out, showing Returned or Lost or not coming back, the quantity, Back to and Condition](checkouts-check-in "Check-outs › Check in")

### Partial returns
When only some of the quantity comes back, the check-out stays open as **Partly returned**, and the list shows how many are still out. Check in the rest the same way when it arrives. Once nothing is left out, the check-out moves to the **Returned** tab.

### Lost or not coming back
Choose **Lost or not coming back** when something won't be returned. Stock doesn't change, because it already left when it was checked out. The check-out records the loss, and a serial number is marked lost. If part of a check-out comes back and the rest is lost, it ends as **Returned**, with the lost quantity shown on its page. If nothing came back, it ends as **Lost**.

### What a return records
A return adds the quantity back at the **Back to** place as a stock change with the reason **Returned**. The note says who it came from and the condition. A serial number goes back in stock at that place, and stock from a lot goes back into the same lot. The check-out page lists each return with who checked it in, when and the condition.

> Tip: A return is checked against the place it goes back to. If you're limited to certain places, you can only return things to places you work in.

## Due dates and overdue items
A check-out is overdue once its due date and time have passed and it hasn't all come back. It turns red on the list and on its page, and moves onto the **Overdue** tab.

Once a day, Magpie looks for check-outs that have become overdue and tells the person who checked it out, the person who has it (if they're on your team) and up to ten people whose role lets them check items in and out. Several at once come as one line ("3 check-outs are overdue · See who has them"). The alert closes on its own when the item is returned or recorded as lost, the check-out is undone, or its due date is moved later. People choose how they hear about it under **Check-outs overdue** in **Notifications › Settings**. See [Notifications and alerts](/help/notifications).

## People you lend to
**Check-outs › Borrowers** lists everyone who has borrowed something or might (your team itself is in **Settings › People**). Team members appear with a **Team** badge after the first time something is checked out to them. Add anyone else, such as contractors, inspectors or another department, with **Add borrower**: a **Name**, and optionally **Email**, **Phone** and **Notes**. Someone added with **Someone new…** on the check-out form lands here too.

Each person's page shows what they have under **Has now**, and their returned and lost check-outs under **History**. **Edit** changes their details. **Archive**, at the bottom of the edit form, hides someone you no longer lend to. You can't archive someone who still has something checked out.

![A person's page, showing the tools they have now with due dates and their history of past check-outs](checkouts-person "Check-outs › People")

## Reports
**Reports › Check-outs and returns** lists every check-out with the item, serial number, who had it, when it went out, when it was due and returned, the quantity and the status. Filter by dates, item or status (including **Overdue**), and download it as CSV, Excel or PDF. See [Reports and exports](/help/reports).

## Related guides
- [Lots and serial numbers](/help/lots-and-serials): track each tool by its serial number.
- [Crew screens for frontline staff](/help/crew-screens): the **Check out a tool** and **Return a tool** buttons.
- [Scanning barcodes and QR codes](/help/scanning): scan a tool to check it out.
