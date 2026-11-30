---
title: "Activity and history"
summary: "See every stock change, who made it and why, follow one item's history, and reverse a mistake without erasing it."
chapter: stock
position: 6
learn:
  - What Activity records for every stock change, and how to filter it.
  - How to see one item's full history, including edits to its details.
  - How to reverse a change, who can, and what reversing doesn't undo.
  - Why nothing in the history can be edited or deleted.
keywords: [activity, history, log, audit, audit trail, audit log, transactions, movements, ledger, who changed, stock history, item history, undo, reverse, reversal, mistake, traceability, user activity, edits]
---
Every change to stock in Magpie is written down once and kept: adding and removing, moves, counts, deliveries, check-outs, picks and imports. **Activity** is that record, newest first. You can't edit or delete an entry. When something was wrong, you record another change that puts it right, so the history always shows what really happened.

## The Activity list
Open **Activity** from the menu. Home's **Recent activity** card shows the latest few, with **See all** for the rest. People on crew screens have a shorter menu without it.

Each row is one change and shows:

- its type and the item, such as *Moved · Oil filter*, or *and 3 others* when it changed several items;
- who made it (or **System**), how long ago, and the note;
- how much it changed: + or − for a single line, the quantity for a move, or the number of items when several changed.

| Type | What it is |
|---|---|
| **Stock updated** | Added, removed or corrected with **Update stock**, the Use and write-off screens, kits and starting stock |
| **Moved** | A move between places |
| **Received** | A delivery received on a purchase order |
| **Count adjustment** | The differences applied when a count was finished |
| **Checked out** / **Returned** | Tools and stock going out to someone and coming back |
| **Picked** | Stock picked for a pick list |
| **Imported** | Quantities brought in from a spreadsheet |
| **Reversed** | A change that undoes an earlier one |

Everyone in your organization can open Activity. If someone's access is limited to certain locations, they only see changes that touched those places.

![The Activity list, with stock updates, moves, check-outs and returns, each showing who made it, when and how much changed](activity-list "Activity")

### Filter the list
Use the filters at the top. They apply as you choose them:

- **Type**: one of the types above, or **All**.
- **Person**: who made the change, or **Anyone**.
- **Location**: changes at a place, including everything inside it, or **Anywhere**.
- **From** and **To**: a date range.

When nothing matches, **Clear filters** starts over. To download changes as a spreadsheet, with item, category and tag filters too, use **Reports › Stock movements** (see [Reports and exports](/help/reports)).

## Open a change
Tap a row to see the whole change. The heading is its type, with who made it and the exact date and time. The table lists each line:

- **Item**, with the lot or serial number;
- **Location**, with its full path;
- **Reason**, such as **Used or sold**, **Damaged**, **Moved out** or **Count adjustment**;
- **Change**, + or −;
- **After**: the quantity at that place once the change was made.

The side panel shows the note and, where it applies, where the change came from: the count it finished (**From the count**, linking to it), or the approval request (*Asked by* one person, *approved by* another, linking to the request). Each change has a **Reference** number, which is handy when you talk about it with someone.

![A stock change approved from a request: the hex bolts removed from a shelf, who asked, who approved, and the Undo this change panel](activity-entry "Activity › Stock updated")

## An item's history
Each item's page has a **History** card with its latest changes. **See all**, or **Full history** in the item's **More actions** menu, opens the full **History** page:

- **Stock changes** lists every change to this item: the reason, the place, the lot or serial number, who and when, the note, the change and how many were left at that place afterwards. Tap one to open it in Activity.
- **Edits** lists what was done to the item itself, with who did it and when: edits to its details (with the old and new values), minimums set or removed, packs, photos and files, and archiving or restoring. The latest 50 are shown.

![The History page for a grease cartridge, with its stock changes listed by reason, place and lot, and the Edits panel beside them](activity-item-history "Item › Full history")

## Reverse a change
If a change shouldn't have happened, open it in Activity and use **Undo this change** on the right:

1. Type why in **Why are you undoing it?** (you must give a reason).
2. Choose **Reverse change** and confirm.

Magpie records a new change of the type **Reversed** with the exact opposite of each line, using the reason **Reversal**. You land on the new entry, which says **Reverses** and links to the original; the original now says **Reversed by** and links back. Both stay in the history.

Only people whose role includes **Approve stock adjustment requests** can reverse changes. The built-in Owner, Admin and Manager roles have it. They need access to every place the change touched.

Some changes can't be reversed:

- a change that was already reversed (each one can be reversed once);
- a reversal itself;
- a change whose stock has since moved on. If the items were used or moved since, reversing would take a place below zero, so Magpie tells you why it can't. The same goes for a serial number that's no longer where the change left it.

When the original change can't be reversed, record a correction with **Update stock** instead.

> Warning: Reversing changes stock and nothing else. If the change came from a count, a delivery, a check-out or a pick list, that count, order, check-out or pick list stays as it was. A reversed change does stop counting toward a job's materials.

## Other records of who did what
Activity covers stock. Other actions are recorded too:

- **Edits** on each item's **History** page, as above.
- **Approvals** keeps every stock request with who asked, who decided and their note (see [Approving stock changes](/help/approving-stock-changes)).
- Each count keeps who counted each line and who finished it (see [Counting your inventory](/help/counting)).
- **Reports › Audit log** lists every change outside stock, one line each: edits to items, places and settings, people and roles, orders, approvals, imports and exports, with who, when, what changed and the device it came from. See [Reports and exports](/help/reports#audit-log).
- **Reports › User activity** shows, for each person, how many stock changes, count entries and other actions they made, and when they were last active.

Both reports are for people whose role includes **View the audit log and user activity**: the built-in Owner, Admin and Manager roles.

## Why nothing is edited or deleted
The history is what makes every number in Magpie trustworthy. Each quantity on screen is the sum of the changes recorded for it, so the history and the stock always agree. Counts rely on it too: when a count is finished, Magpie looks at what moved while people were counting, so legitimate changes aren't overwritten.

So stock changes, count entries and the record of other actions are append-only: once written, they can't be changed or removed by anyone, and the database itself refuses if something tries. Mistakes are fixed with a new change, either a reversal or a correction with a note, and both the mistake and the fix stay visible. If someone deletes their Magpie account, their changes stay in the history under **Deleted user**. The only time this record is removed is when an owner deletes the whole organization.
