---
title: "Approving stock changes"
summary: "Require someone's OK before stock is added, removed or corrected, above a limit if you like."
chapter: stock
position: 5
learn:
  - How to turn on approvals, and how a limit lets small changes through.
  - What approvers can do, and what someone without approval permission sees when they update stock.
  - How to approve or reject one request, or approve several at once.
  - What approving does when stock changed while the request waited.
  - What approvals don't cover.
keywords: [approval, approvals, approve, reject, request, adjustment request, waiting, pending, review, manager, sign off, threshold, limit, permission, bulk, select all, withdraw, cancel, self-approval, four eyes, shrinkage control]
audience: managers
---
With approvals on, a stock change by someone without approval permission doesn't apply straight away. It waits as a request, and stock only changes once someone who can approve says yes. Use it when you want a second pair of eyes on write-offs and corrections, or on anything over a certain size.

## Turn on approvals
Owners and admins turn approvals on in **Settings › General**, in the **Approvals** section:

1. Tick **Stock changes need approval**.
2. Optionally, set **Only changes larger than (units)** (see below).
3. Choose **Save settings**.

From then on, when someone without approval permission adds, removes or corrects stock, the change waits as a request. People who can approve still make changes directly, so a small team is never stuck waiting.

![The Approvals section of Settings › General, with Stock changes need approval ticked, a limit of 10 units, and the purchase order and self-approval settings](approvals-settings "Settings › General › Approvals")

### Only for bigger changes
**Only changes larger than (units)** lets small changes through. With 10, removing 8 applies immediately and removing 12 waits. The limit is in the item's own units and compares the size of the change, whether it's going up or down; for **Set to**, it's the difference between the old and new quantity. Leave it empty to review every change.

### Approving your own requests
By default nobody can approve a request they made themselves. Your own requests then aren't listed or counted as waiting for you, on **Approvals**, its menu number or Home's **Needs you**: the Waiting tab says how many of yours are waiting for someone else, with a link to them, and opening one says "Waiting for someone else to approve". Ticking **Allow people to approve their own requests** in the same section allows it. That setting covers purchase orders too.

## Who can approve
Anyone whose role includes **Approve stock adjustment requests** can approve. The built-in Owner, Admin and Manager roles have it; Members and the frontline role on crew screens don't, so their changes are the ones that wait. If an approver's access is limited to certain locations, they only see and approve requests at those locations.

Approvers see **Approvals** in the menu, with the number waiting. People whose changes wait see **My requests** instead. Both appear while approvals are on, or while something is still waiting.

## Ask for a change
Use **Update stock** as usual (see [Adding, removing and correcting stock](/help/updating-stock)). When a change will need approval, the form says so, for example *Changes of more than 10 units here need approval before stock changes.*

When you save, Magpie checks what it would check if the change applied now: that you can change stock there, that there's enough to remove, that the lot or serial numbers are right, and that a **Set to** is based on the latest number. Problems show straight away rather than when someone tries to approve.

If all is well you see the request's number, for example *Sent for approval (ADJ-000012). Stock will change once it's approved.* The item's page lists it under **Waiting for approval**, noting that these changes aren't in the quantities yet, so nobody records the same thing twice. Approvers get a notification.

The same rule applies to:

- the **Use** and write-off screens on crew screens, and kits;
- starting stock on a new item: the item is created right away and its starting stock waits;
- changes sent through the API or from an offline device (see [The API and webhooks](/help/api)).

## Your requests
**My requests** (called **Your stock requests** on the page) lists the changes you've asked for, newest first, each with its status: **Waiting for approval**, **Approved**, **Rejected** or **Cancelled**. Approvers find their own under the **Mine** tab. When someone decides, you get a notification, and a rejection shows their reason.

### Withdraw a request
Open a request that's still waiting and choose **Withdraw request**. Stock doesn't change and the request shows as cancelled. Only the person who asked can withdraw it.

## Review a request
Open **Approvals**. The **Waiting** tab lists what needs a decision, oldest at the bottom; **Decided** lists what's been approved, rejected or withdrawn. Open a request to see:

- what it does, such as *Remove 23 ea*, the item, the place and the lot;
- **When asked**, **Now** and **After approval**: the quantity when the request was made, today's quantity, and what it will be once approved;
- the reason, the note, the job reference and any serial numbers;
- who asked, how long ago, and from where (**App**, **API**, **Offline device** or **New item**).

Then:

- **Approve** applies the change straight away. Add a note if you like. The change is recorded with you as the person who made it and a note naming who asked, and the entry in **Activity** shows both. You go straight to the next waiting request.
- **Reject** needs a reason, which the person who asked will see. Stock isn't changed.

![A waiting request to remove 12 lock washers, showing the quantity when asked, now and after approval, with the Approve and Reject panels](approvals-request "Approvals › ADJ-000010")

## Approve several at once
On the **Waiting** tab, each row shows the change, who asked, and the quantity now → after approval. A row that says *Stock changed since asked* had its quantity move while it waited.

1. Tick the requests you want, or **Select all** (**Select all on this page** when there's more than one page).
2. Add a **Note for all (optional)** if you like.
3. Choose **Approve selected** and confirm.

Each request is approved on its own, oldest first, so stock goes to the requests in the order people asked. If one can't be approved (not enough stock left, say), it stays waiting and the message says why; the others still go through. You can approve up to 100 at a time. Your own requests aren't on the list unless self-approval is allowed. Each person who asked gets one notification listing what was approved.

There's no bulk reject, because each rejection needs its own reason: open the request to reject it.

![The Approvals list on the Waiting tab, with a request ticked and the bar for approving the selected requests](approvals-waiting "Approvals")

## When stock changed while a request waited
Approving applies the difference that was asked for, not the final number. If a delivery arrived while a correction from 10 to 8 waited, approving removes 2 even though there are now 15, so the delivery isn't lost. The request page warns you when stock changed since it was asked.

If the stock needed is no longer there (it was used meanwhile, say), approval stops and tells you why, and the request stays waiting. You can then reject it.

## What isn't covered
Approvals apply to adding, removing and correcting stock. These have their own controls and aren't affected:

- counts, which have their own review step (see [Counting your inventory](/help/counting));
- receiving purchase orders (orders themselves have a separate approval setting; see [Purchase orders and receiving](/help/purchase-orders));
- moves between locations and check-outs.

Every request, and who decided it, stays on record. See [Activity and history](/help/activity).
