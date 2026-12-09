---
title: "Alerts and notifications"
summary: "Hear about low stock, expiring lots, overdue tools, counts and approvals in the app, by email or as a summary."
chapter: reports
position: 2
learn:
  - What Magpie alerts you about, and who hears about each thing.
  - How the For you and Needs attention lists work, and how to order, move or dismiss a whole group at once.
  - How to choose in-app, email or push for each kind of notification.
  - When to get emails as things happen or as a daily, weekly or monthly summary.
  - How alerts close on their own, what Cleared today means, and when to dismiss one.
keywords: [notification, notifications, alert, alerts, email, push, low stock, out of stock, reorder point, expiry, expiring, expired, overdue, maintenance, digest, summary, daily, weekly, monthly, approval, bell, reminder, dismiss all, order these, cleared today, quiet hours]
---
Magpie watches for things that need doing (stock running low, lots near their date, tools not back, counts waiting) and tells the people who can act on them.

## How alerts and notifications differ
An **alert** is a problem for the whole organization, like "Hex bolts is low". It stays open until it's fixed or someone dismisses it, and every open alert is listed under **Notifications › Needs attention**.

A **notification** is a message for you: alerts you can act on, an approval waiting for you, or a count you're assigned to. Alerts aren't sent one by one. Every 10 minutes at most, Magpie sends each person one line for each kind of alert that's new, saying how many and what to do, such as "14 items went low or out of stock · 1 out of stock · Order these". A single new alert keeps its own words ("Hex bolts is low"). Nobody is told twice about the same alert.

Alerts go out around the clock unless your organization holds them overnight: in **Settings › General**, under **Notifications**, turn on **Hold alerts overnight** and choose the hours (9 pm to 7 am to start with, on your organization's clock). Alerts that come up then wait and go out together when the hours end, and anything fixed, dismissed or covered by a purchase order before then isn't sent at all. Leave it off if someone works nights.

## Where to look
Choose **Notifications** in the sidebar (on a phone, under **More**). The number next to it is how many you haven't read.

- **For you** lists your notifications, newest first. Unread ones are bold with a dot. Choose one to open what it's about; that marks it read. **Mark all read** clears the lot.
- **Needs attention** groups every open alert by kind, and low and out-of-stock items by their vendor, with how many in each: "Northern Filtration: 193 low or out · 41 out of stock". Expired lots and stock come first. A line at the top says what the number counts, such as "12 low or out of stock · 3 expiring soon". There's one stock alert for each item low across all locations, and one for each place with its own minimum. Choose a group to see its alerts, then one to open the item, check-out or count it's about. If you're limited to certain locations, alerts about other locations' minimums are left out.

Home's **Needs you** also says how many items are low or out, and **Stock health** shows every group. Those are worked out from your stock as it is right now, so they're always current, alert or not.

![The Notifications page on the For you tab, with unread notifications about overdue tools and maintenance](notifications-for-you "Notifications")

## What Magpie tells you about
Each kind of notification has a line in **Notifications › Settings**. This is who gets each one, and how they start out:

| Notify me about | When | Who gets it | Starts as |
|---|---|---|---|
| Low or out of stock | An item falls to or below a minimum | People who can manage items or purchase orders | In app, email |
| Expiring stock | A lot is about to expire, or has | People who can manage items or purchase orders | In app, email |
| Check-outs overdue | Something checked out is past its due date | Whoever checked it out, whoever has it, and people who manage check-outs | In app, email, push |
| Maintenance due | A serial-numbered item's maintenance date arrives | People who can manage items or purchase orders | In app, email |
| Approvals waiting for you | A stock change or purchase order needs approval | People who can approve it | In app, email, push |
| Decisions on your requests | Your stock change request is approved or rejected | You | In app, email, push |
| Counts for you | A count starts, or is past its due date | The people assigned to it (see below) | In app, email, push |
| Counts ready for review | A count is ready for review | People who approve counts | In app |
| Imports and exports finished | An import or background export you started is done | You | In app |

### Low and out of stock
Magpie checks after every stock change, and when a purchase order for the item is made, changed, cancelled or closed. It looks at each item's own minimum, which covers all your stock, and at each location's minimum, which covers that place and the places inside it. Only items with a minimum are checked: something out of stock with no minimum is *Out, not stocked*, not an alert. An item that runs out gets an out-of-stock alert in place of its low one, so people hear about it again.

With purchase orders on, nothing is raised for stock that's already on order: when what's on hand plus what's on order is above the minimum, there's no alert, and an open one closes. For a location's minimum, only orders delivering there count. If the order is cancelled, the alert comes back.

The alert closes itself when stock is back above the minimum, when orders cover it, or when the minimum is removed or the item archived. Once a day, Magpie also looks at every open stock alert again. Alerts for a location's minimum only go to people who can see that location. See [Minimums and reordering](/help/reordering) to set minimums.

### Expiring lots
Once a day, Magpie looks for lots with stock that expire within the days set in **Settings › General › Warn about expiring lots (days ahead)** (30 unless you change it), and for lots that have already expired. Each lot gets an *Expiring soon* alert, then an *Expired* one, listing where its stock is. They close themselves once the lot's stock is used up or thrown out, or its date is changed to one further off. See [Lots and serial numbers](/help/lots-and-serials).

### Overdue tools and maintenance
Once a day, any check-out past its due date opens an *Overdue* alert. It goes to the person who checked it out, the person who has it if they have their own Magpie login, and people who manage check-outs. It closes once the item is returned or recorded as lost, the check-out is undone, or it's given a later due date. Serial-numbered items in stock or checked out whose maintenance date has arrived get a *Maintenance due* alert. It closes when the **Next maintenance** date is moved on (or cleared), or the unit is no longer in stock. See [Checking tools in and out](/help/checkouts).

### Counts
When a count starts, the people assigned to it are told, or everyone who counts if nobody is assigned (never the person who started it). A count still open after its due date gets a *Count overdue* alert, sent to the people assigned or, if nobody is, everyone who counts. When counting is done and the count is sent for review, the people who approve counts get *Count ready for review*. Both close when the count is completed or cancelled, and *Count overdue* closes if the due date is moved later. See [Counting your inventory](/help/counting).

### Approvals
When stock changes need approval, the people who can approve a change at that location are told, and the person who asked hears back when it's approved or rejected. Purchase orders waiting for approval go to the people who can approve orders. Once someone approves, rejects or cancels, everyone else's notification about it is marked read. See [Approving stock changes](/help/approving-stock-changes) and [Purchase orders and receiving](/help/purchase-orders).

### Imports and support
When an import or a background export you started finishes, you're told it's ready.

Owners are always told, in the app and by email, each time Magpie support opens the organization. That can't be turned off; see [Letting support help you](/help/support-access).

## Choose how you're notified
Go to **Notifications › Settings**. Your choices are your own, and apply only to the organization you're in (the page says which).

1. For each kind (a line under it says what it sends), tick **In app** to see it under **For you**, **Email** to get an email, and **Push** to get it on your phone.
2. Under **Email**, choose when emails come (see below).
3. Choose **Save**.

Push notifications go to the Magpie iPhone and Android apps. If they aren't set up, the **Push** column is greyed out. A notification that comes by push is also listed under **For you**, because that's where tapping it takes you. Untick every box on a line and you won't be notified about that kind at all.

![Notification settings, with a line for each kind of notification and In app, Email and Push boxes, and the email choices below](notifications-settings "Notifications › Settings")

## Email as things happen, or as a summary
- **As things happen**: an email for each notification.
- **One summary a day, a line for each kind**.
- **One summary a week, on Mondays**.
- **One summary a month, on the 1st**.

Days follow your organization's time zone. A summary has one line for each kind, with how many and a link to act on them ("4 items went low or out of stock · Order these"); a kind with only one notification keeps its own words. It covers the notifications you haven't already read in the app and that haven't been emailed, so nothing comes twice. It only includes the kinds you've ticked **Email** for. If there's nothing new, no email is sent. The choice covers every notification email from this organization; in-app and push notifications still arrive straight away.

> Tip: If you're in Magpie most days, a weekly summary only emails you what you didn't already see in the app.

## Deal with a whole group
Each group on **Needs attention** has buttons for all of it at once:

- **Order these**, on a vendor's low and out-of-stock items, drafts purchase orders for them, worked out as [What to reorder](/help/reordering) does: after what's already on order, and what can be moved from another place. Their alerts close as the orders cover them. You need to be able to manage purchase orders. Without purchase orders turned on, it opens that vendor's **Low and out of stock** report instead, to print or download. Items with no vendor say they need one first.
- **Move before you buy (3)** shows when another place has spare stock for some of the group, with the moves to make.
- **Dismiss all** dismisses every alert in the group, after asking you to confirm.

## Cleared today
Alerts close on their own when what they were about is put right, and **Cleared today: 8** at the top of **Needs attention** says how many did today, and why: "5 back above the minimum · 3 covered by an order". Choose it to see each one. An item that went from low to out of stock isn't counted: its out-of-stock alert carries on.

## Dismiss an alert
On **Needs attention**, people whose role lets them add and edit items see **Dismiss** next to each alert in a group, and **Dismiss all** on the group. Dismissing hides it for everyone, and Magpie keeps who dismissed it.

A dismissed alert stays dismissed while nothing changes: it doesn't come back the next morning or at the next stock change. It comes back, and people are told, if it gets worse (low becomes out of stock, an expiring lot expires) or if it's fixed and then happens again.

> Note: Dismissing doesn't fix anything. After servicing a tool, update its **Next maintenance** date instead: the alert closes on its own.

Most alerts close on their own when the problem is fixed, so you rarely need to dismiss them. Dismiss is for something you've decided to live with for now, like an item you're letting run down.

![The Needs attention tab, with alerts grouped by vendor and kind, each group with Order these, Move before you buy and Dismiss all](notifications-attention "Notifications › Needs attention")
