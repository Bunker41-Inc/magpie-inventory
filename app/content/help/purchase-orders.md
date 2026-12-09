---
title: "Purchase orders and receiving"
summary: "Order from vendors, get orders approved, and receive deliveries into stock, including partial and short ones."
chapter: ordering
position: 2
learn:
  - How to create a purchase order and what each status means.
  - How approvals work, with a limit and without approving your own orders.
  - How to email an approved order to the vendor, and when it's expected.
  - How to receive a delivery, including partial deliveries, lot numbers and serial numbers.
  - What happens to stock and costs when an order arrives, comes up short or is closed.
keywords: [purchase order, po, order, vendor, supplier, receive, receiving, delivery, check in, approval, approve, partial delivery, backorder, short, close, cancel, pdf, packing slip, email, send to vendor, lead time, expected date, late]
features: [purchasing]
audience: managers
---
A purchase order records what you've asked a vendor for, and receiving it is what adds the stock. Each order moves through a few steps, so everyone can see what's been approved, what's on the way and what didn't arrive.

## Before you start
Purchase orders are an optional feature. Owners and admins turn them on in **Settings › General** by ticking **Purchase orders** under **Features**, then **Save settings**. **Purchase orders** then appears in the menu.

Each step needs its own permission. With the built-in roles:

| Step | Who can do it |
|---|---|
| Create, edit, submit, mark as ordered, close and cancel | Owners, admins and managers |
| Approve or send back | Owners, admins and managers |
| Receive | Owners, admins, managers, members and frontline staff |

Totals and unit costs show only to people who can see costs or create orders. You can change what a role can do in [Team members and roles](/help/team-roles).

## Create a purchase order
Go to **Purchase orders › New order**. You need at least one vendor; **Add a vendor** under the vendor field opens the vendor form in another tab. See [Vendors](/help/vendors).

1. Choose the **Vendor**.
2. Choose where it's going in **Deliver to**. It starts as your first location.
3. Check the **Expected** date. When the vendor has a lead time, it starts as today plus that many days, and an order saved with it empty gets the same date. It shows on the list and on staff's **Delivery arrived** screen.
4. For each line, choose the **Item**, then the **Quantity** and **Unit cost**. **Add line** adds another; empty lines are ignored.
5. Fill in **Tax**, **Shipping** and **Discount** if they apply.
6. Add **Notes for the vendor (printed on the PDF)** and **Internal notes** if you need them. Internal notes can still be changed once the order is sent, with **Add a note** or **Edit notes** beside its details.
7. Choose **Save draft**.

The order gets a number like PO-000045 and stays a draft until you submit it. Drafts can be changed with **Edit** or removed with **Delete draft**. Once an order is submitted, its lines can't change.

You can also let Magpie fill in the drafts from your minimums. See [Minimums and reordering](/help/reordering).

![The purchase order form for a draft, with the vendor, delivery place, expected date and its lines](po-form "Purchase order › Edit")

### Ordering in packs
**Per package** is how many of the item's units come in one package. Leave it at 1 to order singly. When an item has a pack marked for orders, such as a case of 12, choosing the item fills it in for you.

When **Per package** is more than 1, the quantity is a number of packages and the unit cost is the price of one package. Receiving 3 cases of 12 adds 36 to stock. See [Units and packs](/help/units-and-packs).

## Order statuses
| Status | What it means |
|---|---|
| **Draft** | Being prepared. Only drafts can be edited or deleted. |
| **Waiting for approval** | Submitted, and needs an approver. |
| **Approved** | Ready to be placed with the vendor. |
| **Ordered** | Placed and on its way. You can receive it now. |
| **Partly received** | Some of it has arrived. |
| **Received** | Everything has arrived. |
| **Closed** | Finished. Anything that didn't arrive is recorded as short. |
| **Cancelled** | Stopped before anything arrived. |

The **Purchase orders** list starts on **Open** (everything from draft to partly received). The tabs across the top show one status at a time; **To receive** shows ordered and partly received orders together.

![The purchase orders list with status tabs and orders from several vendors](po-list "Purchase orders")

## Submit and approve
When a draft is ready, choose **Submit**. If approvals are off, or the order is under the approval limit, it goes straight to **Approved**. Otherwise it waits for an approver.

### Turn on approvals
Approval settings are in **Settings › General** under **Approvals**:

- **Purchase orders need approval**: someone with approval permission must approve before ordering.
- **Only orders totalling at least** (in your organization's currency): an amount of money, compared with the order's total. Leave it empty to approve every order, or enter an amount so smaller orders skip approval. The total is the lines at their cost, plus tax and shipping, less any discount.
- **Allow people to approve their own requests**: off by default. This setting also covers stock change requests.

> Note: Approval applies to everyone who submits, owners included. With self-approval off, someone else has to approve an order you submitted.

### Approve or send back
People who can approve get a notification when an order needs approval, and the purchase orders list and **Needs you** on Home show how many are waiting for them. With self-approval off, an order you submitted isn't counted as waiting for you and has no **Approve** button: it says "Waiting for someone else to approve", and the list says how many of yours are waiting. Open the order and choose **Approve**, or type a reason in **Reason to send back** and choose **Send back**. A sent-back order returns to **Draft**, with the reason added to its internal notes, so it can be fixed and submitted again.

![An order waiting for approval, with the Approve button and a box for a reason to send it back](po-approval "Purchase order › Waiting for approval")

## Place the order
An approved order shows **Ready to send**, with an **Expected** date. It starts as today plus the vendor's lead time, or a later date already on the order; change it if the vendor tells you otherwise. Late deliveries are worked out from this date.

- **Email to vendor** sends the order as a PDF to the email address on the vendor's record, with a copy to you, and marks the order ordered today. Replies go to you. The order shows who it was emailed to and when, and the audit log records it. Magpie only ever sends it to the address saved on the vendor; to send it somewhere else, change the vendor's email first.
- **Mark as ordered** is for orders placed another way: choose **PDF** to open a printable copy, send it yourself (or order by phone or on their website), then mark it ordered.

**Email to vendor** only shows when the vendor has an email address. Without one, the order links to the vendor's page to add it. See [Vendors](/help/vendors).

Either way, the order is now on its way and ready to receive.

The PDF shows your organization's name and, if you've uploaded one in **Settings › General**, your logo. It includes:

- the order number, status and date
- the vendor's name, contact name, email, phone and address, and the delivery place with its address
- the expected date, if there is one
- each line's item, the vendor's part number, and the quantity (with the package size when it isn't 1)
- unit costs, line totals, subtotal, tax, shipping, discount and total, for people who can see costs
- your notes for the vendor

## Receive a delivery
When a delivery arrives, open the order and choose **Receive**. You can receive an order once it's **Ordered** or **Partly received**.

1. Check **Receive into**. It starts as the order's delivery place, and lists only the places you have access to.
2. Type how many arrived in **Arrived now** for each line. **Everything arrived** fills in everything still expected.
3. Add **Notes (packing slip #, damage…)** if you like.
4. Choose **Add to stock**.

On a phone, receiving opens **One at a time**: one line, with a tally clicker under it. Press **+1** for each one that arrived. The − button takes one off, **+10** and **−10** count ten at a time, and dragging the ribbed wheel sideways counts up or down one at a time. To type the number instead, tap it or the keyboard button. Then choose **Next item**. After the last line, **Finish** says how many lines are still empty, with a way back to them, and puts **Add to stock** right there; the notes are just below it. Lines with serial numbers show their serial number box instead of the clicker. **List** shows every line in a table, and a phone remembers the one you chose. On a computer, receiving opens on the list.

![Receiving on a phone, one line at a time: a fuel water separator, and the tally clicker under it showing Still expected 12 ea](po-receive-phone "Purchase order › Receive on a phone")

The stock goes up at that place straight away, and the message says how much of the order is in, such as *Received into Receiving: 4 of 14 lines in.* Receiving doesn't wait for stock change approval, even when stock changes need approval.

![Receiving an order, with arrived quantities and lot number and expiry date fields](po-receive "Purchase order › Receive")

### What receiving records
- Each line's received amount goes up. When every line has arrived in full, the order is **Received**; otherwise it's **Partly received**.
- The order's **Receipts** list shows when it arrived, where, who received it and what came, with a **Stock changes** link to the entry in [Activity](/help/activity).
- If a line has a unit cost, the item's cost is updated to the latest price paid per unit.

You can't receive more than is still expected on a line. Two people receiving the same order at once can't take it past what was ordered, and pressing **Add to stock** twice only receives once.

### Put it away
When a delivery goes into a place like Receiving, the order offers **Put it away** for two weeks, to people who can move stock. Each line still there shows how much, and **To**: where it usually goes. That's the place that already has the most of it, or where it went last time. Change **To** if it's going somewhere else.

![Put it away on a received order: brake parts still in Receiving, most with Shelf A or Shelf B chosen under To and a Move button beside each, and three waiting for a place to be chosen](po-put-away "Purchase order › Put it away")

- **Move** beside a line moves that one.
- **Put all away** moves every line that has a place to go. A line with no usual place (an item you've never stocked) stays until you choose one under **To**.

Each put-away is an ordinary move, noted *Put away* and the order number, and the message after it offers **Undo** for 30 seconds; an undone line is offered again. Lines received straight onto their shelves aren't offered, and the panel goes once everything is put away.

### Partial deliveries
Enter only what came. The order stays **Partly received** and the rest stays on order, so it still counts in **What to reorder**. Choose **Receive** again when the next delivery arrives.

### Lots and expiry dates
Items tracked by lot have a **Lot number** box, and an **Expiry date** box if they have expiry dates. Leave the lot number blank to use the order number as the lot. If the lot already exists with a different expiry date, Magpie stops and tells you, so the dates don't get mixed up. See [Lots and serial numbers](/help/lots-and-serials).

### Serial numbers
Items with serial numbers need one serial number for each unit, in **Serial numbers, one per line**. Type them, use a hand scanner, or choose **Scan** beside the box: the scanner above the order's lines opens, and each press of **SCAN** adds one serial number to that box, its strip saying which item it went to. The camera stays open between presses. A count below the box shows how many you've entered. The scanner and a hand scanner add to the box you last clicked in or chose **Scan** beside (or the only one on the order), even with the cursor somewhere else on the page; a serial number already in the list isn't added twice. When each package holds one unit, the arrived quantity fills in from the serial numbers. A serial number that's already in use (in stock, for example) or entered twice is refused.

### Receiving on crew screens
Staff on the simple crew screens receive from **Delivery arrived** on their Home. It lists orders on their way to their places; **Receive** opens the same receiving screen. See [Crew screens](/help/crew-screens).

## Deliveries that come up short
Sometimes the rest of an order is never coming. You can finish it two ways:

- When you receive the last delivery, tick **Nothing more is coming** before **Add to stock**.
- On a partly or fully received order, choose **Close order**.

Either way the order is **Closed**. Whatever didn't arrive is recorded as short on each line, and the order shows **Closed short** with what's missing. It no longer counts as on order, so if you still need it, it shows up in **What to reorder** again. The **Purchase orders** report counts the lines that came up short.

Only people who can create orders can close them.

## Cancel or delete an order
**Cancel order** stops an order that's a draft, waiting for approval, approved or ordered, as long as nothing has been received against it. Once something has arrived, close the order instead. **Delete draft** removes a draft completely; other orders can't be deleted, so their history stays.

## What gets recorded
Every step (created, submitted, approved, sent back, ordered, received, closed, cancelled) is recorded with who did it and when. Each delivery is a **Received** entry in **Activity**, with the order number and vendor in its note.

The **Purchase orders** report lists orders by vendor and status, with totals and lines short; see [Reports](/help/reports). If you connect your own systems, each status change also sends a webhook; see [API and webhooks](/help/api).
