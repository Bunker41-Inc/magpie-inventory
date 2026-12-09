---
title: "How long stock lasts"
summary: "See how fast each item is used, when it will run out, and the minimum its use suggests."
chapter: ordering
position: 5
learn:
  - How Magpie works out how fast an item is used, and what doesn't count as use.
  - Where days left and the Runs out date show, and how to find what runs out soon.
  - How a suggested minimum is worked out, and how to set many at once and put them back.
  - How a vendor's usual delivery time is learned from your orders.
  - Why some items say there isn't enough history yet.
keywords: [forecast, forecasting, days left, run out, runs out, running out, usage rate, burn rate, consumption, how fast, how long, suggested minimum, recommended minimum, safety stock, lead time, delivery time, seasonal, seasonality, demand]
audience: managers
---
Magpie looks at what you've used to say how long the rest will last. It's worked out from your own stock history in Magpie: nothing is sent anywhere, and no outside service guesses for you.

## How fast an item is used
Open an item and find **How fast it's used**. It says how much you use, such as "You use about 1.3 a day", and what that's based on: how much was used, how many times, and over how many days.

![How fast it's used on an item's page: about 3.6 a week, from 32 used 11 times in the last 60 days, and a suggested minimum of 6 because Northern Filtration Supply takes 3 days, with Set minimum to 6 ea and Every suggestion](forecast-usage "Item › How fast it's used")

What counts as use is stock that left and isn't coming back:

- Stock used or sold, including sales imports.
- Stock thrown out, damaged or lost (**Damaged or lost**).
- Checked-out stock marked as lost when it's checked in.

Stock brought back (**Brought back** on **Use stock**, or a refund in a sales import) counts against it. Counts, corrections, moves between your places, deliveries, imports, stock found and check-ins aren't use, and neither is a change that was undone or reversed.

Magpie looks at the last 90 days, or since the item was added if that's later. The last few weeks count most: each use counts half as much for every 4 weeks it's older. So if you've started using something faster, the rate follows within a few weeks.

A place with its own minimum (see [Minimums and reordering](/help/reordering)) has its own rate, from use there and in places inside it. It shows next to that place under **Minimum by location**.

### Not enough history yet
With fewer than 3 uses, or less than 2 weeks of history, Magpie doesn't guess. The item says "Not enough history yet" and how often it has been used so far. An item not used in the last 90 days says so instead.

Rates are worked out again every night, and straight away for an item whenever it's used, written off or brought back, or a change to it is undone.

## When it runs out
Next to the stock on an item's page, a line says how long what's on hand lasts at that rate, such as "About 12 days left at this rate · runs out around Dec 21". Choose it to go to **How fast it's used**.

In the **Items** list on a computer, the **Runs out** column shows the date and how many days that is. On a phone, an item that runs out within a month says so under its name.

![Items filtered to Runs out within 30 days and sorted Runs out soonest: items out of stock first, marked Out now, then the date each runs out and how many days away it is, such as Dec 20 and 11 days](forecast-runs-out "Items › Runs out within 30 days")

To see what runs out soonest:

1. Open **Items** and choose **Filter**.
2. Under **Runs out**, choose **Within 7 days**, **Within 14 days**, **Within 30 days** or **Before more could arrive**.
3. To put the soonest first, choose **Runs out soonest** under **Sort**.

Items already out of stock come first. Items without enough history come last, with no date.

**Before more could arrive** lists items that will run out before an order could get here: before the delivery expected on an open purchase order, or, with nothing on order, before an order placed today would arrive after the vendor's lead time. **Needs you** on **Home** has a row for these, such as "2 items will run out before more can arrive", with the soonest one. People who can edit items or create purchase orders see it.

### Busier this time last year
With at least a year of history, an item whose next 4 weeks were much busier last year says so, such as "Last December you used 3× as much: 42 L from Dec 9 to Jan 5." It's only said when last year used at least twice the recent rate. It doesn't change the days left or the suggested minimum; it's there so you can order ahead.

## Suggested minimums
When an item has no minimum, or its minimum is far from what you use, **How fast it's used** suggests one, such as "Suggested minimum 9: you use about 1.3 a day and Northern Filtration takes 5 days, plus 7 days to spare."

The suggestion is enough to last while more is on its way, plus a week to spare:

- **Minimum**: what you use a day × (the vendor's lead time + 7 days), rounded up.
- **Usually reorder**: about 4 weeks' use, in whole packs if the item is ordered by the pack.

A minimum is only called far off when it's less than half or more than twice the suggestion, and at least 2 away from it. A minimum set at each place gets its own suggestion there, from use at that place.

Choose **Set minimum to** to use it. Magpie records the change in the audit log, and the item's page offers **Put it back** to undo it.

### Set many at once
Choose **Every suggestion** on an item, or **Suggested minimums** on the items list filtered to **No minimum set**, to open **Suggested minimums**. It lists every suggestion with what it's for, the minimum now and the suggested **Minimum** and **Usually reorder**, each of which you can change.

![Suggested minimums with Show, Category, Vendor and Place, 40 suggestions, and rows with the minimum now and the suggested Minimum and Usually reorder: most marked Higher than needed and unticked, and an engine oil with No minimum, ticked](forecast-suggested-minimums "Items › Suggested minimums")

- **Show** narrows the list to items with no minimum, minimums too low or minimums higher than needed. **Category**, **Vendor** and **Place** narrow it further.
- Suggestions that would raise a minimum, or set one, start ticked. Suggestions that would lower one start unticked, so stock isn't cut back without a look.
- Nothing changes until you choose **Set minimums for … ticked** and confirm. If a number isn't right, nothing is set and Magpie says which row to fix.

Afterwards, **Put them back** returns every minimum the batch set to what it was, for a day, unless someone has changed it since. Each change is in the audit log.

People who can edit items can set minimums. Someone kept to certain places only sees suggestions for place minimums at their places.

### What to reorder
When an item has no **Usually reorder**, **What to reorder** suggests about 4 weeks' use instead of just enough to get back to the minimum, for items used often enough to tell. The line under the item says so, such as "4 weeks' use at about 2 a day". With **Usually reorder** set, that amount is used as before.

## Lead times learned from your orders
The suggested minimum and **Before more could arrive** need to know how long a vendor takes:

- The **Typical lead time** on the vendor, if someone typed one.
- If not, how long the vendor's orders usually take: from the day each order was placed to the day it was first received, the middle of the last 10 orders, once 3 have arrived.
- If neither is known, or the item has no vendor, a week is assumed. The suggestion says so.

A vendor's page shows what its orders usually take, such as "Usually arrives in 6 days (last 8 orders) · you set 5 days". Choose **Use 6 days** to make it the vendor's lead time. Magpie never changes a lead time someone typed by itself. With none typed, the learned one sets the **Expected** date on new orders, and the order says where the date came from. See [Vendors](/help/vendors).

## In the API
The items API includes a `forecast` for each item: how much is used a day, days left, the date it runs out, what it's based on, the suggested minimum and reorder amount, and the lead time used. See [The API and webhooks](/help/api).
