---
title: "People, roles and permissions"
summary: "Invite your team, choose what each person can do and see, and keep people to the places they work."
chapter: team
position: 1
learn:
  - How to invite people by email or with a link, and what happens next.
  - What each built-in role can do, and how to make your own.
  - What every permission allows.
  - How to hide costs from people who don't need them.
  - How to limit someone to certain sites or places.
keywords: [invite, invitation, invite link, share link, join link, group chat, team, user, users, staff, employee, seat, member, role, roles, permission, permissions, owner, admin, manager, viewer, crew, technician, access, custom role, hide cost, hide prices, restrict, location access, site access, suspend, remove, deactivate]
audience: managers
---
Everyone in your organization has one role. The role decides what they can do, and an optional location limit decides where they can do it.

## Invite people
Owners and admins (people whose role lets them invite people and manage roles) go to **Settings › People** and choose **Invite people**.

1. Type their **Email addresses**: one, or several separated by commas or new lines. Everyone you list gets the same role and note. If any address has a problem, like a typo or someone already in the organization, nothing is sent until you fix it.
2. Choose a **Role**. Each one shows its description and a plain summary of what it can and can't do, like whether they'll see costs. On a phone, only the chosen role shows them, so tap a role to see what it can do.
3. Optionally, open **Limit to certain places** and tick the sites or places they work (see [Limit people to certain locations](#limit-people-to-certain-locations)).
4. Optionally, add a **Personal note**. It's shown when they open the invitation.
5. Choose **Send invitation**.

You can only give roles that don't have more permissions than your own, and only owners can invite another owner.

They get an email with a link that works for 7 days. Someone new to Magpie types their name, chooses a password of at least 12 characters, and chooses **Accept invitation**. Someone who already has a Magpie account signs in with the email the invitation went to, opens the link again, and accepts. They land in your organization with the role you chose.

Invitations still waiting are listed under **Pending invitations** on **Settings › People**, with the role, who sent it and when it expires. **Cancel** stops the link from working. If a link expires, invite them again.

### Share an invite link
For a team that's easier to reach in a group chat than one address at a time, make a link instead. On **Invite people**, choose the **Role** (and any places) as above, then under **Or share an invite link** choose when it **Expires after** (1, 7 or 30 days) and how many **People who can join** (1 to 50), and choose **Create invite link**. **Settings › People** opens with the link under **Invite links**: choose **Copy link** and paste it wherever your team will see it.

![Or share an invite link, under the Invite people form: Expires after 7 days, People who can join up to 10, and Create invite link](team-invite-link "Settings › People › Invite people › Or share an invite link")

Anyone who opens the link joins with that role and those places: someone new types their name, email and a password, and confirms their email afterwards, as with any new account; someone signed in joins with one tap. Because anyone with it can join:

- only people who can invite see or make links, and a link can't make an owner (invite owners by email),
- it stops working when it expires or has been used as many times as you chose, and **Turn off** stops it straight away (people who joined stay),
- each person who joins takes a seat on your plan; when the plan is full, the link says so,
- someone you've suspended or removed can't use one to get back in: invite them by email if you want them back.

**Invite links** on **Settings › People** shows each link that still works, with how many have joined and when it expires. Links are turned off in the demo, where everyone shares the logins.

![The Invite people form, with the email addresses box, a list of roles each with a summary of what it can and can't do, the optional place limit and personal note](team-invite "Settings › People › Invite people")

## Built-in roles
| Role | What it's for |
|---|---|
| **Owner** | Everything, including **Plan & billing**, support access, transferring ownership and deleting the organization. |
| **Admin** | Everything except billing and the owner-only tasks above. |
| **Manager** | Runs day-to-day inventory: items, locations, stock, approvals, counts, purchasing, reports, imports and exports, and sees costs. Doesn't manage people, settings or the API. |
| **Member** | Adds and edits items, updates and moves stock, counts, checks items in and out, receives deliveries and views reports. Doesn't see costs. |
| **Crew** | Frontline staff on the simple [crew screens](/help/crew-screens): counts, changes and moves stock, receives deliveries and checks tools in and out. Can't edit items, see costs or view reports. |
| **Viewer** | Looks at items, stock and reports. Can't change stock or items. |

The Crew role is named for your kind of business, like *Technician*, *Store staff* or *Floor staff*. A built-in role's permissions can't be changed. Go to **Settings › Roles** and choose **View** next to a role to see exactly what it includes.

![A built-in role in Settings › Roles, listing every permission with a tick or a cross, and the Copy to a new role button](team-roles-manager "Settings › Roles › Manager")

## Every permission
These are the permissions in **Settings › Roles**, as they appear there. Owners have every one, and admins have every one except **Manage plan and billing**. The last column shows which other built-in roles have it.

| Permission | What it lets people do | Also in |
|---|---|---|
| **Create, edit, archive and label items, and organize categories** | Add and edit items with their photos, barcodes, packs, minimums, lots and serial numbers; print item labels; organize categories; dismiss alerts. | Manager, Member |
| **Create, edit and label locations** | Add, edit and archive locations, and print their labels. | Manager |
| **Add, remove and correct stock** | Update stock, write off waste, and record stock used on a job or for a service. | Manager, Member, Crew |
| **Move stock between locations** | Move stock and restock vans. | Manager, Member, Crew |
| **Approve stock adjustment requests** | Approve or reject stock changes waiting for approval, and reverse a stock change from Activity. | Manager |
| **See costs and inventory value** | See costs, values and totals on screens and in reports. | Manager |
| **Count items** | Count on counts they're assigned to, or that nobody is assigned to. | Manager, Member, Crew |
| **Create, assign and start counts** | Set up, assign, start, edit and cancel counts, and manage count schedules. | Manager |
| **Review counts and apply adjustments** | Review count differences and finish counts, which updates stock. | Manager |
| **Check items out and in** | Check tools and equipment out to people, take returns, and add people. | Manager, Member, Crew |
| **Create purchase orders and manage vendors** | Create, submit and manage purchase orders, and add and edit vendors. | Manager |
| **Approve purchase orders** | Approve or send back orders waiting for approval. | Manager |
| **Receive purchase orders** | Receive deliveries against purchase orders. | Manager, Member, Crew |
| **View reports** | Open **Reports** and save views. | Manager, Member, Viewer |
| **Export data** | Download reports and use **Export everything**. | Manager |
| **Import data** | Import spreadsheets and sales from your till. | Manager |
| **Invite people and manage roles** | Use **Settings › People** and **Settings › Roles**. | none |
| **Manage organization settings and custom fields** | Use **Settings › General** (features, stock rules, approvals), **Custom fields**, **Units of measure** and **Tags**. | none |
| **Manage plan and billing** | Use **Settings › Plan & billing**. | none (owners only) |
| **Manage API tokens and webhooks** | Use **Settings › API & webhooks**. | none |
| **View the audit log and user activity** | Open **Audit log** and **User activity** in **Settings › Security & audit** (with **View reports**). | Manager |

## Make your own role
When no built-in role fits, make one. A common case is a stores lead who should see costs but not approve orders, or a supervisor who approves counts but doesn't order.

1. Go to **Settings › Roles**, open **Advanced: your own roles** and choose **Add role**. It starts with the Member role's permissions. To start from another role, choose **View** next to it, then **Copy to a new role**.
2. Give it a **Name** and, if you like, a **Description**. People see both when they're invited.
3. Tick the **Permissions** it should have. You can only tick permissions you have yourself; the rest are greyed out.
4. Choose **Save role**.

Changes to a role apply straight away to everyone who has it. **Delete role** removes a role you made, once nobody has it.

### Crew screens
Any role except Owner can tick **Use the simple crew screens**. People with that role get a Home with today's counts and big buttons for their everyday jobs, and a shorter menu. It doesn't change what they're allowed to do. Their buttons come with your type of business, and a button only appears for people who can do that job. This works on built-in roles too. See [Crew screens](/help/crew-screens).

## Change someone's role or access
On **Settings › People**, choose **Edit** next to the person. You can change their **Role**, their **Limit to certain places** and their **Status**, then choose **Save**.

- **Suspended** people can't open the organization until you set them back to **Active**.
- **Remove from organization** takes away their access straight away.

Either way, their API tokens and phone app sign-ins for your organization stop working, and their past work stays in the history under their name. You can't edit yourself on this screen. Only owners can change or remove another owner, and an organization always keeps at least one owner.

![Settings › People, listing everyone with their role, one person marked Only with the place they're limited to, and the Invite people button](team-people "Settings › People")

## Hide costs
Costs show only to people whose role includes **See costs and inventory value**. The built-in Member, Crew and Viewer roles don't have it; to hide costs from a manager, copy the Manager role and untick it.

Without it, people don't see cost or value on items and in the item list, the **Cost per unit** field when editing an item, the inventory value on Home, or cost and value columns in reports and their downloads. The API leaves cost out for their tokens too. The selling price still shows, and purchase order totals still show to people who create purchase orders.

> Note: **Export everything** follows the person's role: without **See costs and inventory value** it leaves out the **Cost** column, and someone kept to certain places gets only those places.

## Limit people to certain locations
When you invite someone or edit them, open **Limit to certain places** and tick where they may work. Leave it empty for every location. Your sites (top-level places) come first: a site includes everything inside it, so ticking one site gives them all of it, however many shelves it has. To keep someone to particular places inside a site, open **Choose places**, find them with the search box and tick them.

People with a limit:

- see only those places under **Locations**,
- see only the stock in those places on an item's page, though they still see every item,
- can only change, move and count stock there,
- see only those places in Activity, in counts, and in reports that list stock by place,
- are only told about location minimums there.

On **Settings › People**, their name shows **Only** and the places they're limited to. See [Every site at once](/help/every-site) for working across sites.

## Checked everywhere
Every permission is checked by Magpie on the server, in the apps and in the API, so a hidden button is never the only protection. An API token acts with the permissions and location limit of the person who created it.
