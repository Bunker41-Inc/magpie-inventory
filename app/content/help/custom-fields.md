---
title: "Custom fields"
summary: "Record extra details on every item, like a warranty date, a colour or a supplier link, with the right type of field for each."
chapter: items
position: 4
learn:
  - How to add a custom field and which type to choose.
  - What making a field required means for every way items are saved.
  - How custom field values show on items and travel through imports and exports.
  - How to hide a field and show it again without losing values.
keywords: [custom field, custom attribute, extra field, additional field, attribute, property, metadata, dropdown, picklist, checkbox, date field, warranty, serial, url, link, phone, email, required field, hide field]
audience: managers
---
Custom fields add your own details to every item: a warranty date, a criticality rating, a supplier's web page. They sit with the item's other details and come along in imports and exports.

Owners and admins manage custom fields: their role can **Manage organization settings and custom fields**. Anyone who can edit items fills in the values.

## Add a field
Go to **Settings › Custom fields** and click **Add field**.

1. Type a **Name**, like *Warranty date* or *Criticality*. Each field needs its own name.
2. Choose a **Type** (see below). The type can't be changed later, so pick the one that fits the values you'll enter.
3. For a dropdown, type its choices in **Dropdown choices (one per line)**. The box only appears for a dropdown.
4. Tick **Required on every item** if every item must have a value (not offered for a checkbox). Read [Required fields](#required-fields) first.
5. Click **Save**.

![Settings › Custom fields, listing a text field and a dropdown with its choices](custom-fields-list "Settings › Custom fields")

The list shows each field with its type and, for a dropdown, its choices. A required field has a * after its name. Fields you add are listed in alphabetical order, here and on items.

## Field types
Choose the type that matches what you'll enter. Magpie checks each value when the item is saved.

| Type | Use it for | What's accepted |
|---|---|---|
| **Short text** | A code, a size, a short note | Up to 255 characters |
| **Long text** | Instructions, a longer description | Up to 5,000 characters, in a bigger box across the form |
| **Number** | A weight, a rating, a count | Any number, including decimals and negatives |
| **Date** | A warranty end, a calibration date | A date, picked from a calendar |
| **Checkbox** | Yes or no: *Hazardous*, *Customer-owned* | Ticked or not |
| **Dropdown** | One of a fixed list: *A: stops a machine*, *B: slows work* | One of the choices you typed |
| **Web link** | A supplier page, a manual online | An address starting with http:// or https:// |
| **Phone number** | A service line for the item | Digits, with spaces, brackets, dots, dashes and an optional + at the start |
| **Email** | A support or warranty address | An email address |

Use a dropdown instead of short text whenever the answers come from a set list. Everyone picks the same spelling, and the values stay consistent for exports.

## Fill in values
Custom fields appear on the item form under **More details › Custom fields**, after **Private notes**. A required field's name has a * after it. A checkbox shows its name beside the box.

![The Details box on an item page showing its OEM part number and Criticality values](custom-fields-on-item "An item's Details")

## Required fields
A required field must have a value before an item can be saved, and that applies everywhere an item is saved:

- adding or editing an item on the form
- changes from the item list's bulk bar, which stop with the item's name if one is missing a value
- imports, where rows without a value fail
- naming a new barcode as an item during a count

Items that already exist aren't changed when you make a field required. They need a value the next time they're saved.

A checkbox can't be required: unticked is an answer, so **Required on every item** isn't offered for one.

> Warning: Make a field required only when every item truly has a value. Otherwise quick ways of adding items, like naming a new code during a count, stop working until the field is no longer required.

## Where values show
- **The item page**: in the **Details** box, under the item's other details. Only fields with a value are shown. A checkbox reads **Yes** or **No**, and a web link opens in a new tab.
- **The item form**: under **More details**.
- **Exports**: **Export everything** on the **Reports** page makes a spreadsheet with a column for each custom field, hidden ones included. See [Reports](/help/reports).
- **Imports**: on the column matching screen, each field is offered as **Custom field:** followed by its name. A column whose heading matches a field's name is matched automatically. See [Importing your items](/help/importing).
- **The API**: each item carries its custom field values. See [The API](/help/api).

Custom fields aren't shown in the item list, and the item list's search and filters don't look at them. To search or filter by something, use a tag, a category or a folder instead. See [Locations, folders, categories and tags](/help/locations-folders-categories).

## Change a field
Click **Edit** next to a field to change its name, its dropdown choices or whether it's required, then click **Save**. Values are kept when you rename a field.

> Note: Changing a dropdown's choices doesn't change items that already use one. An item with a choice you removed still shows it, and changes from the bulk bar stop at that item until it's given one of the current choices.

## Hide a field and show it again
Click **Hide** next to a field you no longer need, and confirm. The field disappears from the item form and the item page, and it's no longer required. Every value is kept, and the field stays in the list marked **Hidden**.

To bring it back, click **Show again**. Its values reappear on every item that had one.

There's no way to delete a field outright, so nothing anyone recorded is lost.
