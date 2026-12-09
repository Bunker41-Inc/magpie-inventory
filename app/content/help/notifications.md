---
title: "Alerts and notifications"
summary: "Hear about low stock, expiring lots, overdue tools, counts and approvals in the app, by email or as a summary."
chapter: reports
position: 2
learn:
  - What Magpie alerts you about, and who hears about each thing.
  - How the For you and Needs attention lists work.
  - How to choose in-app, email or push for each kind of notification.
  - When to get emails as things happen or as a daily, weekly or monthly summary.
  - How alerts close on their own, and when to dismiss one.
keywords: [notification, notifications, alert, alerts, email, push, low stock, out of stock, reorder point, expiry, expiring, expired, overdue, maintenance, digest, summary, daily, weekly, monthly, approval, bell, reminder]
---
Magpie watches for things that need doing (stock running low, lots near their date, tools not back, counts waiting) and tells the people who can act on them.

## How alerts and notifications differ
An **alert** is a problem for the whole organization, like "Hex bolts is low". It stays open until it's fixed or someone dismisses it, and every open alert is listed under **Notifications › Needs attention**.

A **notification** is a message for you: an alert you can act on, an approval waiting for you, or a count you're assigned to. When an alert opens, each person who should know gets one notification about it, and not again while it stays open.

## Where to look
Choose **Notifications** in the sidebar (on a phone, under **More**). The number next to it is how many you haven't read.

- **For you** lists your notifications, newest first. Unread ones are bold with a dot. Choose one to open what it's about; that marks it read. **Mark all read** clears the lot.
- **Needs attention** lists every open alert, with out-of-stock and expired lots first, then newest. A line at the top says what the number counts, such as "12 low or out of stock · 3 expiring soon". There's one stock alert for each item low across all locations, and one for each place with its own minimum. Choose one to open the item, check-out or count it's about. If you're limited to certain locations, alerts about other locations' minimums are left out.

Home's **Needs you** also says how many items are low or out, and **Stock health** shows every group. Those are worked out from your stock as it is right now, so they're always current, alert or not.

![The Notifications page on the For you tab, with unread notifications about overdue tools and maintenance](notifications-for-you "Notifications")

## What Magpie tells you about
Each kind of notification has a line in **Notifications › Settings**. This is who gets each one, and how they start out:

| Notify me about | When | Who gets it | Starts as |
|---|---|---|---|
| Low or out of stock | An item falls to or below a minimum | People who can manage items or purchase orders | In app, email |
| Expiring stock | A lot is about to expire, or has | People who can manage items or purchase orders | In app, email |
| Checkouts due and overdue | Something checked out is past its due date | Whoever checked it out, whoever has it, and people who manage check-outs | In app, email, push |
| Maintenance due | A serial-numbered item's maintenance date arrives | People who can manage items or purchase orders | In app, email |
| Approvals waiting for you | A stock change or purchase order needs approval | People who can approve it | In app, email, push |
| Decisions on your requests | Your stock change request is approved or rejected | You | In app, email, push |
| Counts assigned to you | A count starts, or is past its due date | The people assigned to it (see below) | In app, email, push |
| Count discrepancies | A count is ready for review | People who approve counts | In app |
| Imports and exports finished | An import or background export you started is done | You | In app |

### Low and out of stock
Magpie checks after every stock change, and when a purchase order for the item is made, changed, cancelled or closed. It looks at each item's own minimum, which covers all your stock, and at each location's minimum, which covers that place and the places inside it. Only items with a minimum are checked: something out of stock with no minimum is *Out, not stocked*, not an alert. An item that runs out gets an out-of-stock alert in place of its low one, so people hear about it again.

With purchase orders on, nothing is raised for stock that's already on order: when what's on hand plus what's on order is above the minimum, there's no alert, and an open one closes. For a location's minimum, only orders delivering there count. If the order is cancelled, the alert comes back.

The alert closes itself when stock is back above the minimum, or when orders cover it. Once a day, Magpie also looks at every open stock alert again. Alerts for a location's minimum only go to people who can see that location. See [Minimums and reordering](/help/reordering) to set minimums.

### Expiring lots
Once a day, Magpie looks for lots with stock that expire within the days set in **Settings › General › Warn about expiring lots (days ahead)** (30 unless you change it), and for lots that have already expired. Each lot gets an *Expiring soon* alert, then an *Expired* one, listing where its stock is. These stay open until someone dismisses them. See [Lots and serial numbers](/help/lots-and-serials).

### Overdue tools and maintenance
Once a day, any check-out past its due date opens an *Overdue* alert. It goes to the person who checked it out, the person who has it if they have their own Magpie login, and people who manage check-outs. It closes once the item is returned. Serial-numbered items whose maintenance date has arrived get a *Maintenance due* alert, which stays until someone dismisses it. See [Checking tools in and out](/help/checkouts).

### Counts
When a count starts, the people assigned to it are told, or everyone who counts if nobody is assigned (never the person who started it). A count still open after its due date gets a *Count overdue* alert, sent to the people assigned or, if nobody is, people who can manage items or purchase orders. When counting is done and the count is sent for review, the people who approve counts get *Count ready for review*. Both close when the count is completed or cancelled. See [Counting your inventory](/help/counting).

### Approvals
When stock changes need approval, the people who can approve a change at that location are told, and the person who asked hears back when it's approved or rejected. Purchase orders waiting for approval go to the people who can approve orders. Once someone approves, rejects or cancels, everyone else's notification about it is marked read. See [Approving stock changes](/help/approving-stock-changes) and [Purchase orders and receiving](/help/purchase-orders).

### Imports and support
When an import or a background export you started finishes, you're told it's ready.

Owners are always told, in the app and by email, each time Magpie support opens the organization. That can't be turned off; see [Letting support help you](/help/support-access).

## Choose how you're notified
Go to **Notifications › Settings**. Your choices are your own, and apply only to the organization you're in (the page says which).

1. For each kind, tick **In app** to see it under **For you**, **Email** to get an email, and **Push** to get it on your phone.
2. Under **Email**, choose when emails come (see below).
3. Choose **Save**.

Push notifications go to the Magpie iPhone and Android apps. If they aren't set up, the **Push** column is greyed out. A notification that comes by push is also listed under **For you**, because that's where tapping it takes you. Untick every box on a line and you won't be notified about that kind at all.

![Notification settings, with a line for each kind of notification and In app, Email and Push boxes, and the email choices below](notifications-settings "Notifications › Settings")

## Email as things happen, or as a summary
- **As things happen**: an email for each notification.
- **One summary a day**.
- **One summary a week, on Mondays**.
- **One summary a month, on the 1st**.

Days follow your organization's time zone. A summary lists the notifications you haven't already read in the app and that haven't been emailed, so nothing comes twice. It only includes the kinds you've ticked **Email** for. If there's nothing new, no email is sent. The choice covers every notification email from this organization; in-app and push notifications still arrive straight away.

> Tip: If you're in Magpie most days, a weekly summary only emails you what you didn't already see in the app.

## Dismiss an alert
On **Needs attention**, people whose role lets them add and edit items see **Dismiss** next to each alert. Dismissing closes it for everyone.

> Note: Dismissing doesn't fix anything. If the problem is still there the next time Magpie checks (the item's next stock change, or the daily check for dates), a new alert opens and people are told again. After servicing a tool, update its **Next maintenance** date before you dismiss the alert.

Low-stock, overdue and count alerts close on their own when the problem is fixed, so you rarely need to dismiss them. Dismiss is for alerts that stay open until someone acts, like a lot you've already used up or thrown out.

![The Needs attention tab, listing open alerts for out-of-stock items, expired lots and overdue tools, each with a Dismiss button](notifications-attention "Notifications › Needs attention")
