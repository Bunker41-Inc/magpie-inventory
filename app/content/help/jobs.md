---
title: "Jobs and projects"
summary: "Track what each job has reserved, sent out, used and returned, and what its materials cost."
chapter: checkouts
position: 2
learn:
  - How to create a job and move it from planned to active to completed.
  - How to reserve stock for a job so it isn't promised elsewhere.
  - How tools sent out, materials used and parts returned are linked to a job.
  - How Magpie works out what a job's materials cost, and who can see it.
keywords: [job, jobs, project, projects, work order, wo, job costing, job cost, materials, reserve, reservation, allocate, job site, client, vehicle, vin, repair order]
features: [jobs]
---
A job collects everything your inventory does for one piece of work: a repair, a renovation, a work order, a service visit. It isn't a project-management tool. It answers "what did this job take, what's still out, and what did it cost?"

## Turn on jobs
Jobs are an optional feature. Owners and admins turn them on in **Settings › General**: under **Features**, tick **Jobs & projects** and choose **Save settings**. **Jobs** then appears in the menu.

People whose role lets them create and manage jobs can create, edit and delete jobs and reserve stock for them. The built-in Owner, Admin and Manager roles can. Everyone in your organization can see jobs, and what each person can do from a job's page (send tools out, record materials, start a pick list) depends on their own role.

## Create a job
Go to **Jobs › New job** and fill in:

- **Job name**: what people will recognize, such as "Kitchen remodel, 14 Elm St" or a work order number.
- **Client**: who it's for. Optional.
- **Status**: **Planned**, **Active**, **Completed** or **Cancelled**. New jobs start as **Planned**.
- **Starts** and **Ends**: dates. **Starts** begins at today; the end can't be before the start.
- **Vehicle** and **VIN**: for auto repair businesses, the vehicle the job is for. A VIN can have up to 17 letters and numbers, and never uses I, O or Q.
- **Job site location (optional)**: a place in Magpie that stands for the job site, such as a van or a site you set up as a location. It shows with the job.
- **Notes**: anything else.

Choose **Save job**. Magpie gives each job a reference number, like J-00012, that appears with its name wherever you choose a job.

![The New job form with job name, client, status, start and end dates, job site location and notes](jobs-new "Jobs › New job")

## Job statuses
**Planned** and **Active** jobs are open: you can reserve stock for them, and they're the jobs offered when you check something out, record stock used or make a pick list. **Completed** and **Cancelled** jobs are closed. Changing a job to either one releases anything still reserved for it. You can change the status at any time with **Edit**.

The **Jobs** list opens on **Open** jobs, newest first. The other tabs show **Planned**, **Active**, **Completed** and **Cancelled** jobs. Each row shows the reference, client, vehicle and job site.

![The Jobs list on the Open tab, with active and planned jobs and their references, clients and job sites](jobs-list "Jobs")

## Reserve stock for a job
Reserving sets stock aside for a job before anyone takes it. On the job's page, under **Reserved**:

1. Choose the item in **Item to reserve**.
2. Choose where it is in **From…**.
3. Enter the **Qty**.
4. Choose **Reserve**.

The reservation is listed with the item, the place and the quantity. Choose × next to it to release it.

A reservation doesn't take anything off the shelf and doesn't change on-hand numbers. It records the plan on the job, and Magpie leaves reserved stock alone when it suggests moving spare stock from one place to another, for example under **Move before you buy** when you [reorder](/help/reordering). Reservations end when you release them or when the job is completed or cancelled. Stock set aside by a pick list for this job is listed here too, until the list is completed or cancelled.

![The Reserved panel on a planned job, listing four parts with their shelves and quantities, and the form to reserve another item](jobs-reserved "A job's Reserved panel")

## Work from the job's page
An open job's page has a button for each thing you can do for it. You only see the ones your role allows:

- **Send out tools**: opens the check-out form with this job already chosen. See [Checking tools in and out](/help/checkouts).
- **Record materials used**: opens **Update stock** to remove stock, with the reason **Used or sold** and this job already chosen.
- **Pick list**: starts a new pick list for this job. See [Pick lists](/help/pick-lists).
- **Return unused**: opens **Update stock** to add stock back, with this job chosen.

Below the buttons, **Used on this job** lists the materials used, **Tools and equipment out** lists check-outs to the job, and **History** shows the latest 50 stock changes linked to it. You can also leave comments on a job for the rest of the team; see [Comments and mentions](/help/comments).

![A job's page with the four buttons, the materials used with their quantities and costs, the total, and two tools still out](jobs-show "A job's page")

## Tools sent out
Tools and equipment checked out to a job appear under **Tools and equipment out**, with who has them and when they're due. Tools are lent, not used, so checking them out and back in doesn't change what the job cost. When a tool comes back, it stays in the list as returned. Every check-out names who's taking it; the job is extra.

## Materials used
Stock counts as used on a job when it leaves stock linked to that job:

- Removing stock in **Update stock** with the reason **Used or sold** and the job chosen in **Job (optional)**. **Record materials used** sets both for you.
- Using stock from a crew screen's use button with the job chosen. See [Using stock on jobs and services](/help/using-stock).
- Completing a pick list for the job that removes stock from inventory.

Removals with other reasons, such as **Damaged** or **Lost**, still appear in the job's **History**, but they aren't counted as used. A pick list that moves stock to another place, such as the job site, is a move, not a use, until the stock is used from there.

If your organization requires approval for stock changes, a removal by someone who can't approve waits for approval before it counts. See [Approving stock changes](/help/approving-stock-changes).

## Parts returned
When unused parts come back to the stores, choose **Return unused** on the job, choose where they're going and how many, and choose **Save**. It opens with the reason **Returned** and the job chosen. The quantity goes back into stock, and the job's used quantity and cost go down by what came back. On crew screens, **Brought back unused** on the use screen does the same.

> Note: Only additions with the reason **Returned** come off what the job used. Parts added back with another reason, such as **Received**, go into stock without changing the job.

## What a job cost
**Used on this job** totals each item's quantity used, less what was returned, with its cost and a **Total** at the bottom. Each unit is costed at the item's cost when it was used, so changing an item's cost later doesn't rewrite old jobs. Stock changes that were reversed don't count.

Costs only show to people whose role lets them see costs and inventory value. Everyone else sees the quantities without costs.

**Reports › Jobs** lists jobs with their client, status, how many items were used, how many tools are still out and the materials cost. Filter by dates, status or job, and download it as CSV, Excel or PDF. See [Reports and exports](/help/reports).

## Finish or delete a job
When the work is done, choose **Edit**, set **Status** to **Completed** and choose **Save job**. Reservations are released, and the job keeps its history and costs. Its buttons for sending out tools and recording materials go away, so nothing new gets added to it by mistake.

**Delete**, at the bottom of the edit form, removes a job only if nothing has happened to stock for it and nothing was checked out to it. Otherwise mark it **Completed** or **Cancelled** instead.

## Related guides
- [Checking tools in and out](/help/checkouts)
- [Pick lists](/help/pick-lists)
- [Using stock on jobs and services](/help/using-stock)
- [Adding, removing and correcting stock](/help/updating-stock)
