---
title: "Counts are waiting to sync"
summary: "What the saving status on a count means, and what to do when entries are waiting or couldn't be saved."
chapter: troubleshooting
position: 2
learn:
  - What each saving status on the counting screen means.
  - What happens to what you count when the connection drops.
  - Why an entry couldn't be saved, and how to get it counted.
  - How to avoid losing entries that are still waiting on your device.
keywords: [sync, syncing, offline, waiting, waiting to send, saving, saved offline, couldn't be saved, conflict, not saved, lost counts, connection, no signal, wifi, sign out, done counting]
---
On a count, everything you count is stored on your device first and then sent to Magpie. Usually that takes a moment and you never notice. This guide explains the status you see when it takes longer, and what to do when something can't be sent.

## How counts are saved
Each number you type, each **−** or **+** and each scan is saved as an entry. Your device keeps it until Magpie confirms it arrived. Every entry carries its own ID, so if it's sent twice (after a dropped connection, say) Magpie applies it only once and nothing is counted twice.

Your device sends waiting entries as soon as you count something, when the connection comes back, and every 15 seconds while the count is open.

Only counting works this way in the browser. Other screens, such as updating or moving stock, need a connection to save.

## What the status means
The status sits at the top of the counting screen, beside the instructions:

| Status | What it means | What to do |
|---|---|---|
| **Saved** | Everything you counted on this device has reached Magpie. | Nothing. |
| **Saving…** (or **Saving 3 items…**) | Entries are being sent now. | Wait a moment. |
| **3 items waiting to send** | What you counted of that many items is stored on this device, waiting for a connection. | Keep counting. They're sent when you reconnect. Don't sign out. |
| **2 couldn't be saved** | Magpie refused those entries. **See why** lists them, with the reason for each. | See [When entries are refused](/help/troubleshooting-sync#when-entries-are-refused). |

On each line, a pulsing dot means that line is being saved, and a tick means it's counted. When your device loses its connection, a blue bar across the top says **No signal. I'm keeping what you record on this device and I'll send it when you're back online.**

![The top of a count on a phone: the progress card, and the instructions with the status Saved beside a green dot](sync-saved-phone "The saving status on a count")

## Counting without a connection
A count keeps working offline if you opened it on this device while you were online. Scans of codes already in the count are counted on the device straight away. A code it doesn't know yet is kept and matched once you're back online. See [Counting without a connection](/help/counting-offline). Items, moving stock, waste, using stock and restocking work offline too, and their changes wait under **Waiting to send**: see [Working without a connection](/help/working-offline). Other pages show **You're offline** until the connection returns, with links to the counts and items saved on this device.

![A count on a phone with no connection: the blue bar at the top says No signal and that what you record is kept on this device, above the count, one item at a time](sync-offline-phone "Counting offline")

## When entries are refused
Magpie refuses an entry when it can't be applied. When that happens, the instructions at the top of the counting screen are replaced by the reason, in red, until your next scan or entry. The status then says how many **couldn't be saved**. Choose **See why** beside it for the list: each entry shows what you counted and when, the count it was for when that's a different count, and why it was refused. The reasons are:

| Message | Why |
|---|---|
| **Counting has finished on this count. Ask someone who approves counts to send it back for a recount.** | Someone tapped **Done counting** before your entries arrived. |
| **This count is already completed.** | The count was finished and stock updated. |
| **This count was cancelled.** | Someone cancelled the count. |
| **You're not assigned to this count** | The count was given to particular people, and you're not one of them. |
| **You can't count at** *a place* | Your role keeps you to other places. |
| *An item* **at** *a place* **isn't part of this count** | That item or place is outside what this count covers. |

Entries Magpie refused aren't sent again, and they stay on the device until you clear them. Once you've noted what needs counting again, choose **Clear these** under the list. The status goes back to **Saved**.

To get them counted:

- **The count is in review.** Ask someone who approves counts to tick those lines on the review screen and tap **Recount**. The count goes back to counting, and you count those lines again.
- **The count is completed or cancelled.** Its stock can't change any more. Ask a manager whether to start a new count for what you counted.
- **You're not assigned, or the place isn't yours.** Ask a manager to add you to the count or change where you can work.

## Finished offline, but the count is still open
If you tap **Done counting** without a connection, the count is finished on your device and sent once you're back online: your entries first, then the finish. Until then, others still see the count as open. Reconnect, keep the count open (or open it again), and Magpie sends it within a few seconds, then shows the finish screen. If the count was cancelled meanwhile, Magpie says it couldn't be finished.

## Don't lose waiting entries
Waiting entries live in your browser on this device until they're sent, so a few things remove them:

- **Signing out.** Signing out clears what's stored on the device. If entries are still waiting, Magpie asks first, saying how many are **still waiting to sync**. Choose **Cancel** to stay signed in, then reconnect and wait for **Saved**.
- **Someone else signing in.** When a different person signs in on the same browser, anything still waiting from the previous person is removed. On a shared phone or tablet, wait for **Saved** before handing it over.
- **Clearing browser data.** Clearing the browser's history or site data deletes waiting entries.
- **Private windows.** In a private or incognito window, the browser may not let Magpie store entries, and they're lost if you close the page. Count in a normal window.

> Warning: Entries that haven't reached Magpie exist only on that device. If a phone is lost or reset before it reconnects, they can't be recovered.

If Magpie signed you out while entries were waiting, sign in again as the same person and open the count while you're online. The waiting entries are sent.

## Still stuck?
Open the count again while you're online: waiting entries are sent as soon as it opens. To check what arrived, look at the count on another device; everyone's progress updates live. If the status still won't clear, tell us through **Send feedback** in the menu.
