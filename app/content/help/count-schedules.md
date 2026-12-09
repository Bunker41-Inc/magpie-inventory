---
title: "Count schedules and cycle counts"
summary: "Have counts start on their own every day, week or month, and count a few items at a time instead of shutting down for a full count."
chapter: counting
position: 2
learn:
  - How to set up a count that starts on its own every so many days, weeks or months.
  - How cycle counts pick which items to count, least recently counted first.
  - When a scheduled count starts, and who it's assigned to.
  - How to count items that are often off every week.
  - How to pause, change or delete a schedule.
keywords: [schedule, scheduled count, recurring count, cycle count, cycle counting, rolling count, perpetual inventory, daily count, weekly count, monthly count, automatic count, abc, stock take schedule, least recently counted, often off]
audience: managers
---
A schedule starts a count for you on a regular rhythm, with the same places, people and settings each time. A **cycle count** is a schedule that counts a handful of items each time, the ones that have gone longest without a count, so over a few weeks everything gets counted without closing for a big stocktake.

## Why count in cycles
A full count of a busy store or warehouse takes hours and usually means stopping work. Cycle counting spreads it out: 20 items a day, or 150 a week, fits around normal work, and each item still gets counted regularly. Because Magpie picks the items counted longest ago, nothing is left out for long.

You can see how it's going on **Counts**: **Count freshness** shows how recently your stock was counted, and the **Trend** view of **Reports › Count accuracy and differences** shows whether your records are getting more accurate. See [Counting your inventory](/help/counting#count-freshness).

## Open Count schedules
Go to **Counts** and choose **Schedules** (the calendar button next to **New count**). **Count schedules** lists each schedule with how often it runs, how many items each time for a cycle count, whether it's blind, and the date of the next count. Paused ones say **Paused**.

Home's **Counting** card also shows the next scheduled count, or offers **Count regularly** once you've finished a count.

Owners, admins and managers can set up schedules: anyone whose role includes **Create, assign and start counts**.

![Count schedules, with a weekly cycle count of the stores aisles, 150 items each time, and its next date](count-schedules-list "Counts › Schedules")

## Set up a schedule
Choose **New schedule** and fill in **New count schedule**:

- **Name**: such as *Monthly warehouse count*. Each count is named after it, with the date.
- **Every** and **Period**: how often, from **Day(s)**, **Week(s)** or **Month(s)**. *Every 1 week* runs weekly; *every 2 months* runs every other month. **Every** goes up to 52.
- **Starting**: the date of the first count. It starts as tomorrow. On a schedule that's already running, this is the date of the next count.
- **Cycle count: items each time**: leave it empty to count everything in the schedule's places each time. Enter a number to make it a cycle count of that many items.
- **Locations (leave empty for everywhere)**: tick the places to count. Each includes everything inside it.
- **Assign to**: the people who will count. Only people whose role lets them count are listed. Leave it empty so anyone who can count can help.
- **Blind counts**: counters don't see the expected quantity. It starts ticked when anyone in your organization uses crew screens.
- **Active**: untick to pause the schedule.

Choose **Save schedule**.

![The form for a weekly cycle count: the name, every 1 week, the next date, 150 items each time, the aisles ticked, the person assigned and blind counts](count-schedules-form "Counts › Schedules › Edit schedule")

## How scheduled counts start
Once a day, Magpie starts a count for every active schedule whose date has come. Each one:

- is named after the schedule with the date, such as *Weekly cycle count – November 30, 2026*;
- starts counting straight away, with the expected quantities noted at that moment;
- is assigned to the people you chose, as long as they're still in your organization;
- is due 7 days later;
- sends **Count started** to the people assigned, or to everyone who can count if nobody is.

The schedule's next date then moves forward by its period. If a schedule fell behind, for example while it was paused, it starts one count, not one for every date it missed, and its next date jumps ahead to the next one still to come.

From then on it's an ordinary count: it appears under **In progress** on **Counts**, people count it, and someone who approves counts reviews it and updates stock. See [Counting your inventory](/help/counting).

A scheduled count is started on behalf of the person who made the schedule. If they can no longer manage counts, it's started on behalf of an owner instead, so the schedule keeps running.

## Cycle counts: what gets picked
When a schedule has a number in **Cycle count: items each time**, Magpie chooses what to count each time it starts:

1. It looks at every place each item is kept within the schedule's locations (everywhere, if none are ticked), leaving out places with no stock and archived items.
2. It puts the ones that have never been counted first, then the ones counted longest ago.
3. It takes items from the top of that list, up to the number you set.

The count then includes each chosen item everywhere it's kept in the schedule's locations, so a count can have more lines than items. Finishing a count marks every counted line's place as counted today, which moves those items to the bottom of the list for next time.

> Tip: Size a cycle count so everything comes round as often as you want. For example, with 3,000 stocked items and 150 a week, each item is counted about every 20 weeks; at 30 a day, about every 100 days.

## Count items that are often off every week
On **Counts**, the **Often off** list has **Count them every week**. The first time, it makes a weekly schedule named *Often off* of just those items, starting tomorrow, blind if anyone uses crew screens. After that, it adds any new ones to the same schedule. The schedule's page says how many items it counts; ticking places there counts them only in those places. Remove an item by deleting the schedule and making it again.

## Pause, change or delete a schedule
Open a schedule from **Count schedules** to change it.

- **Pause**: untick **Active** and save. Paused schedules start nothing until you tick it again.
- **Change**: edit any field and save. Changes apply to the next count; counts already started keep their places, people and settings.
- **Delete**: choose **Delete** and confirm. Counts it already started stay as they are.

To skip a single count, cancel it from the count's **More actions** menu with **Cancel this count…**; the schedule carries on.
