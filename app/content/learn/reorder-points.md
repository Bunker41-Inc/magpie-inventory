---
title: How to set minimums and reorder points
search_title: How to set reorder points and minimums
summary: Reorder when stock falls to what you use while waiting for a delivery, plus a cushion. Use per day × lead time in days + safety stock.
position: 5
icon: cart
keywords: [reorder point, reorder level, minimum stock level, min max, par level, safety stock, lead time, reorder point formula, when to reorder]
help: [reordering, forecasting]
updated: 2026-12-09
---
A reorder point, or minimum, is the stock level that tells you it's time to order more. Set it to what you'll use while you wait for a delivery, plus a cushion for surprises: reorder point = average use per day × lead time in days + safety stock. If you use 10 a day, deliveries take 5 days and you want 20 spare, reorder when you're down to 70.

## The three parts

### Use per day

How many you use, sell or give out on an average day. Work it out from a period long enough to smooth out the odd busy day, such as the last 30 to 90 days. Divide the total used by the number of days.

If use changes with the seasons, use a recent period that looks like the weeks ahead, not a yearly average.

### Lead time

How long it takes from deciding to order until the stock is on the shelf. That's more than the supplier's delivery time. Include:

- the time it takes you to notice and place the order,
- the supplier's time to ship and deliver,
- the time to receive it and put it away.

If you only order on certain days, such as every Tuesday, add the longest wait until the next ordering day.

### Safety stock

A cushion for when use runs higher than usual, or a delivery is late. Without it, your reorder point only works on an average week, and you'll run out roughly whenever things are busier than average.

## A worked example

Take a made-up café that goes through milk:

| Part | Amount |
|---|---|
| Average use | 10 litres a day |
| Lead time | 3 days (order Monday, it arrives Wednesday, on the shelf the same day) |
| Safety stock | 10 litres, about one day's use |

Reorder point = 10 × 3 + 10 = **40 litres**.

When the fridge drops to 40 litres, it's time to order. In an average week, about 10 litres are still there when the delivery arrives.

## How much safety stock

There's no single right answer. Hold more safety stock when:

- **lead times are long or unreliable,**
- **use goes up and down a lot** from one week to the next,
- **running out is expensive,** like a job that can't be finished or a customer who goes elsewhere.

Hold less when the item is expensive to keep, takes up a lot of room, or expires quickly.

A simple start is a few days of use. Then adjust: if you still run out, raise it; if stock always sits well above the minimum when deliveries arrive, lower it.

## How much to order

The reorder point says *when* to order. How *much* is a separate decision. Think about:

- **pack sizes** and the supplier's minimum order,
- **shelf life,** so you don't order more than you'll use before it expires,
- **space,** and how much cash you want tied up in stock,
- **how often you want to order.** Ordering two weeks' use at a time means fewer orders than ordering three days' worth.

Many businesses order "up to" a level: enough to bring stock back to a set amount each time.

## Minimums for each location

If you keep stock in more than one place, one total minimum isn't enough. A warehouse might be fine with 200 filters in total while one service van has none.

Give each place its own minimum, based on what's used *there*. For a van, the "lead time" is the time until its next restock from the shop, not the supplier's delivery time. Before ordering more from a supplier, check whether another location has spare to move. See [managing stock across several locations](/learn/multi-location-inventory) and [van stock](/learn/van-stock).

## Review them

Minimums go stale. Use changes, suppliers change, items get added. Review them:

- **every few months,** for your most important items,
- **after you run out,** to see whether the minimum or the lead time was wrong,
- **before a busy or quiet season,**
- **when a supplier changes** its delivery times.

A minimum is only as good as the stock records behind it. If the records are wrong, the alert comes too early or too late. [Regular counts](/learn/cycle-counting) keep them honest.

## Doing it in Magpie

Each item can have a minimum for all locations together, and its own minimum at any place, such as a van or a shelf. **Usually reorder** sets how many you normally order at once. Home's stock health shows what's healthy, low or out, and alerts tell you when something drops.

What to reorder works out each amount after what's already on order, and suggests moving spare stock from another place before buying. Once an item has been used a few times, Magpie suggests a minimum from how fast it's used and the vendor's lead time. Once a few orders from a vendor have arrived, its page says how long they usually take, and one tap makes that its lead time.

See [Minimums and reordering](/help/reordering) and [How long stock lasts](/help/forecasting).
