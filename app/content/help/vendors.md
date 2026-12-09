---
title: "Vendors"
summary: "Keep your suppliers' details in one place, link items to who you buy them from, and use their part numbers on orders."
chapter: ordering
position: 3
learn:
  - How to add, edit, archive and restore a vendor in Settings › Vendors.
  - How to link an item to its vendor and record the vendor's part number.
  - Where vendors and their part numbers show up on purchase orders, reorder suggestions and reports.
  - Who can see vendors and who can change them.
  - How Magpie learns how long a vendor's orders usually take, and how to use it as the lead time.
keywords: [vendor, vendors, supplier, suppliers, distributor, manufacturer, wholesaler, part number, vendor sku, supplier sku, mpn, lead time, delivery time, usually arrives, account number, contact]
audience: managers
---
A vendor is anyone you buy from: a distributor, a wholesaler, a manufacturer or the shop down the road. Each item can name its usual vendor, and every purchase order is made out to one.

## Find your vendors
Go to **Settings › Vendors**. The list shows each vendor's name, with the contact, email and phone under it. Choose a vendor to see their details and **Items from this vendor**, which lists the first 50 of their items by name.

Anyone in your organization can look at vendors. People who can create purchase orders can add, edit, archive and restore them; with the built-in roles, that's owners, admins and managers.

With the built-in roles, managers don't have **Settings** in their menu. They can reach a vendor from the **Vendor** link on any purchase order, and add one from **Add a vendor** on the new order form.

![The Vendors list in Settings, with each vendor's name and email](vendors-list "Settings › Vendors")

## Add a vendor
Choose **Add vendor** and fill in what you know. Only the name is required.

| Field | What it's for |
|---|---|
| **Name** | The vendor's name. Each vendor needs a different name. |
| **Contact name**, **Email**, **Phone** | Who to talk to. These are printed on your purchase orders. **Email to vendor** on an approved order sends it to this email address, and only this one. |
| **Website** | Starts with http:// or https://. It's a link on the vendor's page. |
| **Your account number** | Your account with them, for your reference. |
| **Typical lead time (days)** | How long they usually take to deliver. New orders and orders marked as ordered expect delivery this many days later. |
| **Address** | Printed on your purchase orders. |
| **Notes** | Anything else your team should know. |

Choose **Save**. To change a vendor later, open it and choose **Edit**.

The account number, lead time and notes stay in Magpie. They aren't printed on purchase orders. Magpie uses the lead time for an order's expected date, so a late delivery shows as late, and to suggest minimums and spot items that will run out before more can arrive (see [How long stock lasts](/help/forecasting)).

### How long their orders usually take
Once 3 orders from a vendor have arrived, the vendor's page says how long they usually take, such as "Usually arrives in 6 days (last 8 orders) · you set 5 days". It's the middle of the last 10 orders, from the day each was placed to the day it was first received. Choose **Use 6 days** to make it the vendor's lead time; it's recorded in the audit log. Magpie never changes a lead time someone typed by itself. When the vendor has no lead time, the learned one sets the expected date on new orders and is used for suggestions, and both say so.

You can also add vendors as you go:

- On an item's form, type a name in **Or type a new vendor's name** under **Vendor**. If a vendor with that name already exists, the item is linked to it; otherwise it's added. This needs the same permission as adding a vendor.
- When you import items, a **Vendor** column links each item to the vendor with that name, adding any that are new. See [Importing items](/help/importing).

![A vendor's page, with contact details, the lead time learned from its last orders with Use 6 days, and the items bought from them](vendors-show "Settings › Vendors › vendor")

## Link items to a vendor
Open an item, choose **Edit** and find **More details**:

- **Vendor**: who you usually buy it from.
- **Vendor's part number**: the vendor's own number for the item, up to 64 characters.

Both show in the item's **Details**. Searching for items finds them by the vendor's part number too, so you can type the number from a vendor's invoice or catalogue. For other numbers the part goes by, such as OEM or old numbers, use **Other part numbers** instead. See [Adding items](/help/adding-items).

An item has one vendor. If you buy it from several, link it to the one you usually order from; you can still make an order out to any vendor and add the item to it.

## Vendors on purchase orders
Every purchase order is for one vendor. When you create one by hand, you choose the **Vendor** first and then add any items. See [Purchase orders and receiving](/help/purchase-orders).

**What to reorder** uses each item's vendor to group its suggestions. An item without a vendor can't be ordered from there: its row says **Set a vendor**, and the box to tick it is greyed out. When you choose **Create draft orders**, you get one draft for each vendor and delivery place. See [Minimums and reordering](/help/reordering).

### Vendor part numbers on orders
Drafts made from **What to reorder**, or from a count's **What to order**, copy each item's vendor part number onto the line. The PDF you send prints it in a **Vendor SKU** column, so the vendor can match each line to their catalogue. Lines added by hand print the item's current vendor part number.

The PDF also prints the vendor's name, contact name, email, phone and address in its **Vendor** box.

## Archive a vendor
When you stop buying from a vendor, open it, choose **Edit**, then **Archive** and confirm. An archived vendor leaves the **Vendors** list and the vendor menus on items and new orders. Existing purchase orders keep it, and items already linked to it stay linked until you change them.

Archived vendors are listed under **Archived vendors** at the bottom of **Settings › Vendors**, with the date each was archived. Open one to see its details and items; it's marked as archived.

### Restore a vendor
To start buying from a vendor again, choose **Restore** beside it under **Archived vendors**, or on its page. It's back in the **Vendors** list and the vendor menus straight away, with its details as they were.

> Note: An archived vendor's name stays taken, so adding a new vendor with the same name isn't allowed. Restore the old one instead.

## Vendors in reports
The **Low and out of stock** report can be filtered by vendor, so you can see everything to reorder from one supplier. The **Purchase orders** report can be filtered by vendor too, with each order's status, total and lines that came up short. See [Reports](/help/reports).
