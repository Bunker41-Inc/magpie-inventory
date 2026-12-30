# Changelog

What changed in each release of Magpie (docs/RELEASING.md). Updating a self-hosted copy:
`docker compose pull && docker compose up -d`.

## 2.3.18 (2026-12-30)

* Opening a photo, a file or an export while signed out leads to the sign-in page. It showed an error page instead:
  after a session had run out with a page still open, for example. Signing in then opens Home, or the Exports page
  for a download.
* Updated nokogiri, rubyzip, Trix, Bootsnap, rdoc and Kamal for security advisories. rubyzip opens the Excel files
  people import. If you deploy with Kamal, run `bin/kamal proxy reboot` before your next deploy: Kamal 2.13 needs the
  newer kamal-proxy and stops until it's running (docs/DEPLOYMENT.md). The Docker Compose install doesn't use it.

## 2.3.17 (2026-12-18)

* Someone who sets up an organization gets a few emails in its first month to help it get going, the most useful
  first: an import that stopped or was left part way, to whoever started it; nothing added after two days, with the
  quickest ways in; items but no count after a week; and, the last, "did it fit?" when nothing has been set up and
  nobody has been back for a week. Each goes once, no more than one a week, at 10 in the morning where the person
  is, and not once they've done the thing. Replies come to the Magpie team.
* Someone invited gets one reminder three days in, while the invitation still has a day left; the link in the first
  email still works. Whoever sent invitations hears when they run out unanswered.
* Each of these emails says why it came, with a link to turn them off without signing in, and mail apps offer the
  same as an unsubscribe button. The switch is also in Notification settings. Account and security emails, alerts
  and digests are separate. The Privacy Policy on magpieinventory.com says these are sent and how to stop them.
* Self-hosted copies don't send any of them: they're for magpieinventory.com (`CHECK_IN_EMAILS`).
* Updated crass, which the HTML sanitizer uses to read CSS, for two security advisories.

## 2.3.16 (2026-12-15)

* The public site has a page for founding sponsors, at `/sponsors`, for hardware makers, platforms and technology
  companies that want open inventory software to grow. It says what Magpie does today beside what's planned, why
  sponsor, four yearly levels in Canadian dollars (Community Sponsor, Supporting Partner, Technology Partner and
  Founding Patron) and custom partnerships, what sponsorship pays for, the next twelve months without dates, and who
  administers the money (Bunker41 Inc.). Sponsorship gives no equity, ownership, exclusivity or control, and it isn't
  a charitable donation.
* Its inquiry form emails the Magpie team, and replying answers the person who sent it. Nothing is kept on the site,
  and there's no payment there. Mistakes are listed above the form, and each one leads to its field.
* "Sponsors" is in the public site's menu and footer, with a line on the home page, and the page is in the sitemap
  and llms.txt. The repository's GitHub page has a Sponsor button.
* The Privacy Policy on magpieinventory.com says what the sponsorship form collects and how long it's kept.
* Updated Puma, pg, Bootsnap, image_processing and debug.
* Self-hosted copies don't have the public site, so nothing changes for them beyond the updates.

## 2.3.15 (2026-12-14)

* The public site has a page comparing open source inventory software, at `/open-source-inventory-software`. It sets
  Magpie beside InvenTree, Odoo Community, ERPNext, Snipe-IT, HomeBox and OpenBoxes: what each one is for, then
  licence, hosting, Docker, store apps, stock counts, counting with no connection, a phone's camera and stock in
  several places. Each answer comes from that project's own pages, read on December 14, 2026, and every page read is
  listed.
* The home page is titled "Open source inventory management software", and the open source page "Self-hosted, open
  source inventory system". The open source page also answers questions about what the licence allows, installing
  Magpie, what a copy on your own server includes, what Magpie is for, and the price.
* llms.txt, the summary AI assistants read, and the features list name the Android app. They used to say only
  iPhone and iPad.
* Every version since 1.0.0 has a release on GitHub, with its notes from this changelog.
* Self-hosted copies don't have the public site, so nothing changes for them.

## 2.3.14 (2026-12-14)

* The features page on the public site says count freshness is on Counts, where it is. It used to say Home.
* The iPhone app 2.1.2, with 2.3.13's thumbwheel fix, is uploaded to App Store Connect. It reaches the App Store once
  Apple has reviewed it.
* Nothing else changes in how Magpie works. Some automated tests that failed now and then were made reliable, and the
  docs on testing, the iPhone and Android apps and hand scanners were brought up to date.

## 2.3.13 (2026-12-13)

* Quick taps on the counter's + and − keys no longer zoom the page. A double tap anywhere never zooms now, in the apps
  and in browsers. In the iPhone and Android apps a pinch doesn't zoom either, as on any app screen; browsers and the
  installed web app still pinch-zoom. The apps' text doesn't yet follow the phone's text size, so to enlarge it in the
  apps use the phone's own zoom (Zoom on iPhone, Magnification on Android). This works in the apps already installed,
  with no update needed.
* In the iPhone app, dragging the counter's thumbwheel to the right no longer goes back to the previous screen. Since
  iOS 26 a swipe to the right anywhere on a screen goes back, and it took the thumbwheel's drag. Screens with a
  thumbwheel now turn that swipe off; the swipe from the left edge and the back button still go back. This needs the
  next iPhone app update, 2.1.2.
* The Android app 2.1.2, on Google Play since 2026-12-12: the bottom bar runs to the edge of the screen in one piece,
  with Android's buttons sitting on it, and matches Magpie on the web in light and dark mode.

## 2.3.12 (2026-12-12)

* The Android app is on Google Play, beside the iPhone and iPad app on the App Store. The public site has both stores'
  badges under the home page's buttons, under the inventory count app page's buttons and in every page's footer. The
  answer to "Is there an app to download?", the comparison with Sortly and Trakr, and Help › Devices now say Google
  Play for Android, where they used to say Android was in the browser. Help › Devices also says the store apps sign in
  to magpieinventory.com, so a copy of Magpie on your own server is used in the browser. Self-hosted copies don't
  have the public site, so only the help changes for them.

## 2.3.11 (2026-12-12)

* Every button on the counter now shows when it's pressed, counting one item at a time and receiving one line at a
  time. Before, a tap often looked as if nothing had happened: iPhone Safari and the apps' screens skipped the press
  that was drawn, and a quick tap was over before it showed. Now a press always shows for a moment, however quick the
  tap. The +1 plunger sinks and darkens with its teal cap pushed in, −1 and the keyboard key sink, ±10 and Next sink
  with a teal flash, and SCAN, the scanner's cover and the each-or-box switch press too. At zero, −1 and −10 are faded
  and don't press, since there's nothing to take off. Screen readers read them as dimmed, and the keyboard can still
  reach them. No change to the iPhone or Android apps is needed.
* The public site has a page on counting with a phone, at `/inventory-count-app`: the counter, counting together and
  without signal, what to count, review, and the first count building the list. It also has a page for Canada, at
  `/inventory-software/canada`, on where Magpie is made and where its data is kept, with links to every city and
  business page. And there's an "Inventory count sheet" guide with a free CSV template. The home page is now titled
  "Inventory management software and stock count app". Self-hosted copies don't have the public site, so nothing
  changes for them.

## 2.3.10 (2026-12-11)

* The help on hand scanners says which one has been checked: a generic Bluetooth scanner, in a web browser and in the
  iPhone and Android apps, where everything works, including a scan with the cursor in a count's box and scanning
  after leaving the app and coming back. USB scanners, rugged phones' built-in scanners and other models haven't been
  checked yet, so the help still asks you to test yours under Hand scanner in Your account first. No change to how
  Magpie works.

## 2.3.9 (2026-12-11)

* On a count, a number that looks like a barcode isn't saved as how many there are. A hand scanner can type too slowly
  to be told from a person, and then its code lands in the box with the cursor. A number that's only digits (four or
  more) and is the barcode of something on the count, bigger than a count can be (1,000,000), or starts with 0 is
  asked about instead: **Count it as a scan**, or **Save it as the count** when that really is how many. This works
  in the list, one at a time and when counting in packs, offline too. Numbers typed with commas are never asked about.
* The help, the Hand scanner section of Your account and the public site no longer say that hand scanners work with
  Magpie, since no particular model has been checked yet: they say Magpie takes their scans, and to test yours first.
* On a phone 320 px wide, an item's page could scroll sideways: the Update stock button didn't fit beside the photo.
  On phones the item's buttons now have their own row under the photo. Tablets and computers are unchanged.

## 2.3.8 (2026-12-11)

* Hand scanners (USB or Bluetooth scanners that type like a keyboard, and rugged phones' built-in scanners set to type)
  are steadier. With the cursor in a number box, such as a count line's quantity, a scan no longer types the barcode
  in as the number: the box keeps its number and the scan counts or chooses the item. A `/` in a code no longer jumps
  to Search, a held-down key is never taken for a scan, and Android keyboards that send keys as "Unidentified" are
  read. A screen with a form that has unsaved changes isn't left for a scan. Your account has a Hand scanner section
  to test a scanner and, per device, set what each code ends with, a prefix or suffix to remove, how fast it types
  and the shortest code. The scanners on screen say "Ready for your hand scanner" once one has been used. Every
  scanner's scans now go through one path, so a scan delivered twice is counted once, and the same code scanned twice
  still counts twice. No change to the iPhone or Android apps is needed. No physical scanner has been checked yet:
  docs/HAND_SCANNERS.md has the list to try (ADR-091).

## 2.3.7 (2026-12-11)

* The public site has three more city pages: North Bay, Barrie and Ottawa, at `/inventory-software/<city>`. Each has
  its own content: service trucks and ordering ahead in North Bay, builders, trades and tools in Barrie, approvals,
  test gear and records that can't be edited in Ottawa. Help in all three is by email. The cities are listed along the
  highways, from Sault Ste. Marie to Ottawa, in every public page's footer, the sitemap and llms.txt. Self-hosted
  copies don't have the public site, so nothing changes for them.

## 2.3.6 (2026-12-11)

* The public site has a page for each of Sault Ste. Marie, Sudbury and Toronto, at `/inventory-software/<city>`:
  what Magpie does for the work that's common there, the business pages that fit, how to get help (in person in
  Sault Ste. Marie, where Magpie is made; by email elsewhere) and each city's own questions. Every public page's
  footer links them, and they're in the sitemap and llms.txt. Search engines and AI assistants are now told where
  Magpie is made. Self-hosted copies don't have the public site, so nothing changes for them.

## 2.3.5 (2026-12-11)

* Counting one item at a time on a phone, choosing another place under "Counting at" switched the screen to the list.
  It now stays on one at a time, showing that place's items. The same happened when someone else changed
  the count while you were counting, for example by sorting out a barcode Magpie didn't know. The counter now stays as
  it was, with the number you were on.

## 2.3.4 (2026-12-10)

* In the iPhone app, going back from an item to the list no longer loads every photo again: the app keeps the photos
  it has shown and draws them from the phone. Signing out clears them, as before.

## 2.3.3 (2026-12-10)

* Photos load faster. Your browser keeps each one for a year instead of five minutes, so a list's photos appear
  straight away after the first visit. An item photo's two sizes are made in the background as it's added, rather than
  the first time someone opens it. Each photo also takes fewer steps to check and send. Who can see a photo is checked
  as before.

## 2.3.2 (2026-12-10)

* Signing in on a phone or computer someone else used could lose the first number you counted: Magpie clears the
  last person's offline data as the page opens, and on a slow device that cleared yours too, along with the number
  waiting to be sent. Only the other person's data goes now.
* The demo account is now a café, Daybreak Coffee, with a photo on every item: coffee, milk by lot and expiry date,
  pastries, cups and lids by the case, and an espresso machine, grinders and coffee urns with service dates. It used to
  be a hardware store with grey boxes where the photos go. It's rebuilt every night as before, at the same address.
* The tools and equipment page's phone screenshot shows Ridgeline Builders' circular saw.

## 2.3.1 (2026-12-10)

* Signing out shows **Signing out…** over the page straight away, with a spinner, while Magpie clears what the device
  keeps for working offline. Until now the page looked the same for those few seconds, as if the tap hadn't worked.
* The iPhone, iPad and Android apps hide the tab bar (the sidebar on an iPad) while you're signed out, and while you
  make your first organization. Every tab opened the sign-in page, so tapping one seemed to do nothing. The bar comes
  back as soon as you're signed in. It needs the next build of each app.

## 2.3.0 (2026-12-09)

Magpie 2.3 is easier to find. The public site has a page for every kind of business, a page each comparing Magpie with
Sortly and Trakr, and eleven plain guides to running inventory well. Links to it preview with a proper picture, and
search engines and AI assistants get what they need to describe it.

* Six more pages for kinds of business: warehouses, construction, auto repair and body shops, shops and retail stores,
  office supplies, and small businesses, each with screenshots from its own example business. A business type's page
  lists the tool check-out buttons under what you start with only when that type starts with check-outs on.
* `/sortly-alternative` and `/trakr-alternative`: what Magpie adds, where each of them is ahead, every row of the
  comparison for the two, and how to move across. `/compare` links to both.
* `/learn`: guides to doing a stock count, cycle counting, blind counts, measuring accuracy, setting reorder points,
  moving off a spreadsheet, FIFO and FEFO, tracking tools, keeping vans stocked, tracking food waste and managing
  several locations. Each works whatever you use today and ends with how Magpie does it.
* A link to any public page shows a picture made for it, 1200 × 630, with the page's title and description, in chats,
  posts and emails. Titles with an apostrophe no longer show as `What&#39;s new`.
* Titles and descriptions say what people search for ("Restaurant and café inventory app for counts and waste"), and
  pages carry structured data: the product and its App Store listing, questions and answers, breadcrumbs, and articles
  for the guides.
* `/llms.txt` and `/llms-full.txt` describe Magpie for AI assistants, and every help guide and inventory guide is also
  Markdown: add `.md` to its address.
* The header has Learn, and Industries opens as two columns; the footer adds Compare and switch, and Learn.
* Addressable is updated to 2.10.0 for its security advisories (used only by the test tools).

## 2.2.2 (2026-12-09)

* A number typed straight after opening a count, before the count's list had finished loading, is asked about when
  it's far off what was expected ("That's a lot more than the 10 ea expected — right?"). Until now the question didn't
  come.

## 2.2.1 (2026-12-09)

* The Android app, before its first release: pages it opens through the device's offline copy (the service worker) are
  the app's, where they came back as the website's with its own tab bar and back links once the app had been opened over
  https; Back steps back through a tab's pages before going to Home; signing in or out starts every tab again, so the
  sign-in page is no longer one Back away from Home; the shopping list's **Print** opens the system print dialog; and
  the first scan after allowing the camera shows the camera, where it said camera access was blocked until it was opened
  again.

## 2.2.0 (2026-12-09)

Magpie 2.2 has one scanner everywhere: the Scan page, the stock screens, receiving, barcode boxes and a count's list
all scan in place with the same mechanical scanner, and the full-screen camera is gone from the web. In the iPhone app
(2.1.0, build 33 and up) the Scan tab presses SCAN on the scanner on screen, and the shopping list prints. The public
home page shows the app above the fold.

* The public home page shows the app beside the headline on a computer, and right under the buttons on a phone, so it's
  in view without scrolling.
* The shopping list's **Print** works in the iPhone and iPad app, with the system print sheet (app 2.1.0, build 33).
  Older versions of the app, and the Android app for now, don't show the button, instead of showing one that does
  nothing.
* The Scan button in the tab bar, **Scan** on Home, and the scan buttons on Search and the item list open a scanner
  like the counter's: the camera in a window, a strip under it and a **SCAN** button. Each press reads one code and
  the strip says what it is (the item's name and picture, its SKU, where it is and how many are on hand, or a place)
  without leaving the page; tap it to open it, or press again for the next one. An unknown code turns the light amber
  and offers **Create an item with this barcode**. The last few scans are listed under it, and **Type a code** stays
  for labels that won't scan. Offline it looks codes up on the device. In the iPhone app the Scan tab opens it too and
  then presses **SCAN**, as the side buttons do (app 2.1.0, build 33); older versions of the app keep their
  full-screen scanner, and what it reads shows on the page.
* The same scanner is built into the screens where a scan fills something in, instead of the full-screen camera.
  Update stock, Move stock, Check out, Add what came in, Use stock and logging waste have it above the search box: it
  starts shut, **SCAN** opens it, and each press after that reads one code. An item turns the light green, shows its
  name and carries on with it; a place's label starts Update stock or Move stock there, as before; a code that's
  nothing turns it amber, offers **Create an item with this barcode** to people who can add items, and the scanner
  stays ready. Receiving an order with serial-numbered items has one scanner for the order: **Scan** beside a line
  sends the scans there and opens the camera, each press adds one serial number to that line, and the strip says
  which item it went to (amber for one already in the list, or when no line is chosen). The camera stays open
  between presses, and it works offline. The tab bar's Scan button, the iPhone app's Scan tab and its side buttons
  press **SCAN** on these screens; older versions of the app keep their full-screen scanner.
* The full-screen camera is gone from the web: every scan goes through that scanner. A barcode box's scan button (on
  an item's page, the new item form and the item form offline) opens it under the box; one press reads the code into
  the box and puts it away. A count's list has it at the top: **Scan to count** and **Scan the first item** open it,
  each press counts as before, and the list jumps to the line and marks it, offline too. The item page's scan button
  now fills in its box. A hand scanner's codes show on the scanner on screen, and on a screen without one an unknown
  code opens the Scan page with it, which looks it up on the device when offline. The scanner has a flashlight button
  when the camera has a light, and **Scan from a photo** when the camera can't start. The camera picker is gone: it
  uses the back camera. In the Android app the scanner's camera runs in the page, asking for camera access first,
  with the full-screen scanner only when it can't have it, and the Scan tab presses **SCAN** on the scanner on screen.

## 2.1.0 (2026-12-09)

Magpie 2.1 works things out for you, from your own records only: how long stock lasts and the minimums its use
suggests, vendors' real lead times, your usual amounts, alerts grouped by vendor that clear themselves, approval limits
in money, and items whose counts are often off. It also adds Undo, put-away after receiving, invite links, a shopping
list for businesses that buy at the shop, smarter imports and search, and fixes for counting and working offline.
Updating a self-hosted copy needs nothing more than the new image; quiet hours for alerts are off unless you turn
them on in Settings › General.

* Typing a number and tapping **Done counting** straight away could ask "1 of 1 not counted yet. Finish counting anyway?" about the line just counted, when the phone was slow to save the number. Done counting now waits for it.
* How long stock lasts (ADR-078), worked out from your own stock history only. An item's page says how fast it's used
  ("You use about 1.3 a day: 39 ea used, 30 times, in the last 90 days") and how long what's on hand lasts ("About 12
  days left at this rate · runs out around Dec 21"); places with their own minimum get their own. Use is stock used,
  sold, thrown out, damaged or lost for good, less what's brought back; counts, corrections, moves, deliveries and
  anything undone aren't. The last few weeks count most, and with fewer than 3 uses or under 2 weeks of history it says
  there isn't enough history yet. Rates are kept up to date every night and whenever an item is used, so the items list
  can sort 30,000 items by them.
* The items list has a **Runs out** column, a **Runs out soonest** sort and a **Runs out** filter (within 7, 14 or 30
  days, or before more could arrive). Home's **Needs you** has a row for items that will run out before an open order
  or one placed today could arrive.
* Suggested minimums: an item with no minimum, or one far from what it uses, suggests one (what it uses a day × the
  vendor's lead time plus 7 days to spare) and a usual reorder amount (about 4 weeks' use, in whole packs), with one tap
  to set it. **Suggested minimums** lists them all to check, change, narrow by category, vendor or place and set at
  once; lowering ones start unticked, every change is in the audit log, and **Put them back** undoes the batch for a
  day. **What to reorder** suggests about 4 weeks' use for items with no **Usually reorder**, instead of just enough to
  get back to the minimum.
* Lead times learned from your orders: a vendor's page says how long its orders usually take ("Usually arrives in 6
  days (last 8 orders) · you set 5 days") with one tap to use it. With no lead time typed, the learned one sets
  expected dates and forecasts, and says so; one someone typed is never changed.
* With a year of history, an item whose coming weeks were much busier last year says so ("Last December you used 3× as
  much").
* The items API gives each item's `forecast`: daily use, days left, the date it runs out, what that's based on, and
  the suggested minimum and reorder amount with the lead time used.

* One clock everywhere (ADR-072). Times on screen, in emails, exports, imports and the API follow your own time zone if
  you chose one in Your account, else the organization's. Before, the organization's zone never reached the screen:
  anyone who hadn't picked their own saw UTC. The counting screen and the list of changes waiting on a device use the
  same zone. Recurring counts are made on the organization's own day: they're checked every hour, not once at midnight
  UTC.
* Every new organization starts with one place named after the business, so the first scan has somewhere to go.
  **Add example places** is on unless turned off, and says what it adds for the business type ("Bean There Café › Back
  room, Fridge, Freezer and Front counter"): the business's own premises become that place, and vans and job sites sit
  beside it. The setup screen says the business type can't be changed later (the name and currency can), and picks the
  currency from the device's time zone or language (America/Toronto: Canadian dollars).
* The count screen opens where you last counted, and **Counting at** sits above the counter and its empty state. With
  **All locations** chosen, a code Magpie doesn't know is kept to name instead of refused, and naming it asks **Where
  was it?** An empty counter offers **Scan the first item** instead of a second **Done counting**.
* Home keeps a short **Getting set up** list: add your places, add your items or import a list, invite someone, and
  print labels. Each step stays until it's done or skipped (**✕**, for everyone in the organization), and people only
  see the steps they can do. It replaces the Getting started list (count, review, schedule, invite) and the "No
  barcodes?" steps on the first-run card. **Import** is in the Items page header, not only when the list is empty.
* Crew with nothing to count are told so. Their Count button says "Nothing to count right now", or how many counts are
  waiting, and Counts says a manager starts them, with their other jobs to hand, instead of "Start with one shelf".
* Signing up says what's wrong in plain words ("The passwords don't match"), and the header doesn't offer **Create
  account** on the sign-up form, even after a mistake. **Invite people** takes several addresses at once, separated by
  commas or new lines, all with the same role. On a phone only the chosen role spells out what it can do, so the choice
  stays in view.
* Search says how many items match, and **See all** opens the rest in Items with the same search. Each result shows
  how much there is and where most of it is, among the places you can see ("39 in Aisle 01 › Shelf A · 1 more place").
* Search finds a part by any number on it: its SKU, the vendor's part number, other part numbers (OEM, aftermarket,
  old) and custom field values, with or without dashes or spaces (LF11355 finds LF-11355), or part of one (1355). A
  misspelt word is corrected to a word your own items use ("oil filtr" shows the oil filters and says so). With nothing
  found, **Did you mean** offers the nearest names before **Add as a new item**. The item pickers on Use, Damaged or
  lost, Move, Update stock and Check out search the same way, and Check out's search box now shows what it finds.
* Add item warns as you type when an item already has the same name, SKU, barcode or part number ("Already have Oil
  filter, bypass spin-on (LF-11355) · 39 ea in Aisle 01 › Shelf A — open it?"). Saving still adds the new item.
* Places are listed as a tree everywhere you choose one: each place, then the places inside it, with numbers counting
  up ("Aisle 2" before "Aisle 10"), by their full path. Messages and lists name a place by as much of its path as tells
  it apart: "Moved 2 ea from Aisle 01 › Shelf B to Receiving".
* Long item names show in full in search results, pickers and phone lists, instead of being cut off; one-line buttons
  keep the end of the name, where the size or part number is.
* **Adding several** places takes ranges: "Bin 1-12" adds Bin 1 to Bin 12, "Bin 01-12" keeps the zeros, "Shelf A-F"
  adds Shelf A to Shelf F, and the form shows what it will add before you save (up to 200 at a time).
* Offline, search finds items by their other part numbers and custom fields too. Devices fetch their copy again once
  after updating.
* One meaning of low everywhere (ADR-074): at or below a minimum, for all locations or one. Out of stock with no
  minimum is **Out, not stocked**, its own group in Stock health and the item filters, and isn't counted as at risk.
  Home's ring says what it adds up to ("1,495 of 30,000 low or out · 82 on order · 9,287 with no minimum"), and before
  any item has a minimum it offers **Set minimums** instead of a 0% ring.
* What's on order shows where stock does: on the item page ("12 ea on order · PO-000040 · due Dec 14", linking to the
  order), in the item list, on the Low and out of stock report (with an On order column) and in the reasons on What to
  reorder. An item whose shortfall open orders cover is **On the way** (or **On order** while the order is a draft or
  waiting), in blue rather than red, has its own **On order** filter, and doesn't raise or keep low or out-of-stock
  alerts or a Needs you row. Needs you says how many are already on order, and lists orders not sent yet.
* What to reorder puts the most urgent first (out of stock, then furthest below the minimum), shows each row's minimum
  and why it's there ("min 9 · have 4 · 12 on order"), and sums the order up at the top by vendor. **Draft orders for
  all, one per vendor** drafts every row on every page at once, however many lines. On a phone, on hand, on order and
  the vendor sit under each item, so nothing needs a sideways swipe.
* Expected dates follow the vendor's lead time: drafts, new orders left without a date and **Mark as ordered** expect
  delivery that many days later (the date can be changed), so a late delivery shows as late.
* **Email to vendor** on an approved order sends the PDF to the address on the vendor's record, with a copy to you, and
  marks it ordered. Without an address, the order says where to add one.
* With self-approval off, your own purchase order or stock change isn't offered to you to approve or counted as waiting
  for you, on the order, the lists, Approvals or Home; it says it's waiting for someone else.
* Needs attention and the Low and out of stock report say in one line what their numbers count.
* API: the summary's `health` adds `on_order` and `not_stocked`; `out` and `no_minimum` no longer include out-of-stock
  items with no minimum.
* Imports guess columns from what's in them as well as their headers: a column of your places' names is the Location
  whatever it's called ("Where"), UPC and EAN numbers are the Barcode, a maker's part number ("Mfr Part #") goes in your
  own custom field for it (like OEM part number) or other part numbers, and a Max column sets **Usually reorder** to Max
  less Min. Several columns can be other part numbers.
* Imports match units instead of making one per word: pc, pcs and ea are Each, gal is Gallon, and so on, against your
  own units. A sleeve, case or box with a count in the file ("12oz hot cups (sleeve of 50)") is counted one by one with
  the sleeve as a pack, so 14 sleeves is 700 at the cost per cup; this can be turned off. Any other word becomes a new
  unit counted in whole numbers (not 2 decimals), and the preview lists **New units** and **Packs** before anything is
  added. A quantity with more decimal places than its unit allows is a problem for the row instead of being rounded.
* The import preview says what will happen: **New items**, **Items updated**, **Rows skipped** and **Stock to add**
  (only the stock that goes in, with the change for existing items set to the file's count), and **Where it goes** in a
  line above the table ("12 rows → Bean There Café › Fridge (2), Back room (6)"), so a phone shows it without swiping.
  Rows of existing items say **Kept** or what they're set to with what's there now, and a Unit column shows what each
  row is counted in. A later row for an item that's skipped is skipped too, instead of adding a second item. The
  finished import compares its stock with the preview.
* Places an import makes go inside your site (the one you put quantities in, or your only one), not beside the
  business, unless the name says it's a place of its own, like a van or a store. When a name is in more than one place,
  the rest of the path decides ("Aisle 07 / Shelf A"), then the site.
* An import nobody has picked up says after two minutes that it's waiting to start, and on a copy you run yourself, to
  check that background jobs are running.
* Invite links (ADR-077): **Create invite link** on Invite people makes a link to share in a group chat, for one role
  and any places. It expires after 1, 7 or 30 days, takes as many people as chosen (1 to 50), can be copied again or
  turned off under People, counts against the plan's seats, and can't make an owner. Someone suspended or removed
  can't use one to come back. Only people who can invite see links; they're off in the demo.
* Limiting someone to places starts with your sites, each including everything inside it, with every place inside them
  under **Choose places** and a search box, on Invite people and when editing someone. A parts room with 160 shelves
  shows its few sites first.
* Choosing a place for an item on Use, Damaged or lost, Move, Update stock, Check out, Check in and receiving lists
  where the item is first, with how much ("Aisle 01 › Shelf A · 36 ea"), then the places you used lately, then the
  rest as a tree (ADR-075). **From where?** starts where you last took that item from if there's still some there,
  else where most of it is, instead of the first place in the list. "Only 4 ea here" shows under the amount as you
  type, before Save. Changing the place keeps what you'd typed.
* Use: ticking **Brought back unused** changes the form to say what Save will do (**Back to where?**, **Put back 2
  ea**).
* The job reference is remembered for the rest of the day for each person, on any phone or computer, even after
  signing in again, and on the offline screens too. Clear it to start a new job.
* Move goes back to choosing the next item after saving, and **To** starts where you last moved something.
* Check out: tools and serial-numbered items have a **Check out** button on their page, and the list of check-outs has
  a search box (item, person or serial number).
* Café crew: **Add what came in** asks only how many, the lot number and the expiry date, and the message says what
  was added ("Added 6 ea of Oat milk, lot B15, to Fridge."). A new lot of an item that keeps track of expiry needs its
  date, on Update stock too. **Throw out** on an expired lot starts at the whole lot.
* Offline: a stock form that's open when the connection goes keeps what was on it (item, place, amount, job
  reference), and the places and job reference start as they do online. Once a change made offline is sent, the
  message says **Sent ✓**. A stray "null" no longer shows under Use. Tapping into a screen in the first second after
  signing in no longer holds up the device's first download for a minute, and a download that fails is tried again in
  a few seconds.
* After someone else had used the device, opening the app with no connection showed the bare words "You're
  offline." instead of the offline page, until the app updated. Clearing the previous person's copies deleted it too.
* **Undo** (ADR-076): after Use, Damaged or lost, Move, Update stock, a kit, Check out or a put-away, the toast offers
  Undo for 30 seconds to the person who made the change. It records a reversal ("Undone by …"), says what it put back
  ("Undone. Put back 2 ea of Gloves at Shop."), and withdraws a stock change still waiting for approval. It's refused,
  with what to do instead, once anything newer has changed that stock, when it would need approval, or after someone
  approved it. It needs a connection, and says so offline or while a change to the same item is still waiting to send
  from the device.
* Kits take each line from its own place: where you last took it from if there's enough there, else where there's
  enough (most first), else where there's most. Each line shows the place and how much is there ("Stores › Oil room ·
  210 L"), and can be changed. A line that's short there says so before you save ("Only 3 ea there"), and so does the
  form. **From where?** for the whole kit is gone.
* After receiving into a place like Receiving, the order offers **Put it away**: each line goes where most of it
  already is, or where it went last time, one at a time (**Move**) or all at once (**Put all away**), and the place can
  be changed. The receipt's toast says how much of the order is in ("Received into Receiving: 4 of 14 lines in.").
* Counting asks about a number far off what was expected ("That's a lot more than the 2 ea expected — right?") and
  saves it all the same. Blind counts never show the expected number; the review flags the line instead ("A lot more
  than expected: worth a recount").
* The counting screen's offline status counts items, not taps: "3 items waiting to send" instead of "7 saved offline —
  will sync".
* The finish screen's numbers agree: the differences are in what you counted (**Didn't match**), with others' noted
  below the list, and time reads "3 h 40 min" instead of "220 minutes".
* Kestrel Steel (`bin/rails demo:large`) has two kits: a 250-hour service for the haul trucks and a hydraulic service
  for the wheel loaders. Its put-aways are recorded against their receipts, as the app's are.
* API: transactions add `reversal_of_id`, the transaction a reversal takes back (null for anything else).
* Fewer taps (ADR-080). **Use** and **Damaged or lost** start at your usual amount for the item, the one you entered
  most often in your last ten, and say so under the field ("Your usual: 4 qt"). Only your own changes from the last 90
  days count, requests waiting for approval included; kits and undone changes don't. Offline the same, from the
  device's copy. Kits keep their own amounts.
* **Check out** offers the people who borrow that tool most often (the last 180 days, up to three, not you) as one-tap
  choices above **Who's taking it?**. Nobody is chosen until you choose: before, it started on the person checking out.
  Choosing yourself says so ("That's you. If someone else is taking it, choose them instead."). Offline too.
* **Kits** suggests one for items used together: on the same job reference, the same day, on at least 3 jobs in the
  last 90 days ("These 3 often go on the same job — make a kit?"). It shows on Kits, and after a Use on a job that
  matches one. **Make a kit** opens the form with the items and their usual amounts, to check and save; **Not a kit**
  stops offering that set to anyone in the organization. For people who can manage items.
* Search puts what you used lately (the last 30 days) first among equally good matches, the latest first: the search
  box, Search, and the item pickers on the stock screens. An exact name or SKU still comes first.
* **Shopping list**, for businesses that buy at the shop rather than ordering from vendors (purchase orders off): what's
  low or out, how much to buy (its **Usually reorder** amount, else about 4 weeks' use for items used often enough
  to tell, or enough to be back above the minimum if that's more), and where it goes, grouped by store (the item's vendor). Tick things off as you buy them; the ticks stay on the phone until
  they're added. **Add what I bought** records everything ticked as received in one go, one stock change per item,
  with Undo. It prints, and asks for a lot number for items that keep lots. It's on Home's low row, the low items
  list and the low stock report. With purchase orders on, those offer **Order what's low** as before, and the shopping
  list points to What to reorder.
* Searching a count offline matches items the way it does online (words starting the name or SKU, or a whole label
  code or barcode), so "washer 104" no longer also finds an item whose random label code happens to contain 104.
* Offline, a count tab or place chosen while the list was still being drawn could show the view before it: "To count"
  chosen, and every line on the screen. Only the latest view is drawn now.
* **Needs attention is grouped** (ADR-079): by kind, and low and out of stock by vendor, with how many ("Northern
  Filtration: 193 low or out · 41 out of stock"). Each group offers **Order these** (draft orders for that vendor, as
  What to reorder drafts them; without purchase orders, that vendor's Low stock report), **Move before you buy** when
  another place can spare it, and **Dismiss all**, which asks first and keeps who did it. Opening a group lists its
  alerts with their own Dismiss.
* A dismissed alert stays dismissed while nothing changes, instead of coming back the next morning or at the next stock
  change. It comes back if it gets worse (low becomes out of stock, expiring becomes expired) or clears and happens
  again.
* Alerts clear themselves, and say why: back above the minimum, covered by an order, minimum removed, a lot used up or
  thrown out, maintenance done, a tool returned, lost or given more time, a count finished, reviewed or moved to a later
  date. Changing an item's minimum or archiving it clears its alert at once. Needs attention shows **Cleared today: 8 ·
  5 back above the minimum · 3 covered by an order**, and lists them.
* Fewer, better notifications: one line per kind with how many and what to do ("14 items went low or out of stock · 1
  out of stock · Order these"), sent every 10 minutes at most. An organization can hold them overnight: **Hold alerts
  overnight** in Settings › General, off unless turned on, with the hours to choose (9 pm to 7 am to start with).
  Nothing is sent for stock that's on order, or for an alert that cleared or was dismissed first. The emailed summary
  has one line per kind with a link to act on it. Notification settings explain each kind, and say whether alerts go
  out day and night or wait overnight.
* The demo's Kestrel Steel uses a few dozen fast-moving filters, fittings, seals and bolts on most jobs and counts them
  every Friday, and mechanics take a few without booking them out, so how long stock lasts, suggested minimums and
  **Often off** all have something to show. The help guides have new screenshots of them.
* **Approvals in money**: stock changes can wait for approval when they're worth more than an amount (quantity times
  the item's cost), as well as or instead of more than a number of units. Over either limit waits. An item with no cost
  waits under a money limit alone. Undo still refuses when putting a change back would need approval. Settings explain
  both, and say a purchase order's limit is its total.
* The approver sees, before deciding: who asked and their role, what the change is worth and which limit it's over,
  stock before and after, the last count there, the latest changes there, and how the person's recent requests went.
  Approvals list each request's value for people who see costs.
* **Often off**: items whose counts were off in 3 of their last 4 (or off by a lot of money) are flagged on the item
  page, on Counts and on the review, and places where a third of the lines counted are off are listed on Counts. Counts
  offers a spot check of them now or **Count them every week** (a weekly schedule of just those items). The flag never
  shows what was expected, and on a blind count's review only approvers see it.

## 2.0.0 (2026-12-08)

Magpie 2.0 is simpler: jobs, comments, pick lists and the separate sales imports are gone, folders and categories are
one thing, and sixteen reports are six. Updating deletes what the removed features held: jobs and their links,
comments and mentions, pick lists and reserved stock, the old flat categories, and imports made on the Sales imports
pages. Stock history keeps every change, though not which job it was for. On a self-hosted copy, use **Export
everything** on Exports before updating to keep a copy.

* Counting one at a time has its own scanner (ADR-070). A camera window sits at the top of the counter, behind a
  shutter, and **SCAN** at the bottom reads one barcode per press, so the camera never counts what drifts past it. A
  read counts one (or the pack) and moves the counter to that item; **+1** counts the rest. Every scan is saved at once:
  the last one shows under the window with what it came to and **✓ Saved**, and **Undo** takes it back. In the iPhone
  app the volume buttons (and Camera Control on iPhone 16) press **SCAN**, and the Scan tab does too while counting.
  With the scanner open the counter gets compact (Next beside SCAN, ten at a time under the keyboard button), so the
  camera, the number, SCAN and Next fit an iPhone SE. In a count of several places, a scan with **All locations**
  chosen counts the item wherever it is in the count instead of asking for a place first.

* Pick lists are gone (ADR-071): the Pick lists page and menu item, Pick lists in Settings › Features, the "Pick items
  on pick lists" and "Create and assign pick lists" permissions, the warehouse crew's **Pick an order** button, overdue
  pick lists under Needs you, scan to pick, the pick sheet PDF and picking offline. Reserved stock went with them, since
  only pick lists made it, so What to reorder no longer holds any back when it suggests moves. To get parts ready for a
  job, move them to where the work is, or take them out with a kit. Stock picked before the upgrade stays in Activity,
  item history, reports and exports as *Picked*. Upgrading drops the pick list and reservation tables, and takes the
  module and the permissions out of every organization and role. A pick still waiting to send on an old device is
  refused and changes nothing.
* A sent order's internal notes can still be changed: **Add a note** or **Edit notes** beside its details, for people
  who manage purchase orders, recorded in the audit log. A draft changes them on Edit, as before.
* Six reports instead of sixteen (ADR-069): **Inventory on hand** (by item or by location), **Inventory valuation**,
  **Low and out of stock**, **Stock movements** (all changes, transfers, or waste and write-offs), **Count accuracy and
  differences** (by count, differences or trend) and **Stock usage and inactive inventory**. The reports that were
  folded in are views of these, with the same rows and totals, chosen at the top of the report; saved views and
  downloads keep the view. Purchase order and check-out reports still show when those are on.
* **Inactive** stock: what's on hand and hasn't moved in 90 days, or any number of days, most valuable first. A count's
  adjustment or a correction fixes the record and doesn't count as moving. Set it to count only use to see the old dead
  stock list.
* The audit log and user activity are in **Settings › Security & audit**, for the same people as before, with the same
  filters, saved views and downloads. Saved views of the old reports open the report and view that replaced them.
* Comments and @mentions are gone (ADR-065). Items, counts and purchase orders no longer have a Comments section, and
  Notifications › Settings no longer has Mentions and comments. Mention notifications already sent are deleted, and
  Export everything no longer has a comments file. The notes and reasons on each record stay as they were.
* Crew Home buttons come from your type of business (ADR-067). Roles no longer choose their own; each person still
  sees only the buttons for jobs they can do, and the crew screens switch in Settings › Roles lists them. Settings ›
  Roles shows the built-in roles first, with making your own under Advanced (open once you have some).
* Till sales are a kind of import (ADR-068). On Import a file, choose **Sales or usage**, or use **Import sales** on
  Imports: match the columns (the item by SKU, barcode or name, how many sold or were used, and optionally where and
  when), choose where they sold, check the preview and take them off stock, as with any import. What comes off stock
  is recorded exactly as before, so Usage, Waste and Home count it the same, and the same file uploaded twice still
  isn't taken off twice. Taking it off stock now runs in the background, with a notification when it's done, and the
  rows that didn't match can be downloaded. The separate Sales imports pages are gone, with the imports made there.
* Jobs are gone (ADR-064): the Jobs page and menu item, Jobs & projects in Settings › Features, the "Create and manage
  jobs" permission, job cost, the Jobs report, reserving stock for a job, and the vehicle and VIN for auto repair. In
  their place, an optional **Job reference** (up to 60 characters, such as a work order or RO number) on Use on a job
  (and its kits, and offline) and on Update stock, for businesses whose staff use stock on jobs. It's filled in with the
  last one you used today, and shows on Used today, in Activity and on approval requests. The Usage report has a Job
  reference column and filter, to see what went on one job. The API takes `job_reference` on `POST /api/v1/adjustments`
  and returns it on transactions (and the `stock.changed` webhook) and approval requests. Check-outs go to a person (not
  a job). Upgrading drops the jobs table and every job link: a check-out to a job alone moves to a contact with the
  job's name. A change queued offline before the upgrade still applies, without its job.
* Folders and categories are one thing now, called categories (ADR-066). Categories sit inside each other as folders
  did, and each item has one. They're managed from Items (New category, and the pencil to rename or move one);
  Settings › Categories is gone, and so are the old flat categories, so items keep only what were their folders.
  Counting a category, the report filter and Every site's filter include the categories inside it, and the accuracy
  trend and valuation compare top-level categories. Imports read a Category or a Folder column as a path, like
  *Tools > Power tools*; the template and exports have one Category column. Items in the API have `category_id` and
  no `folder_id`, and phones and browsers fetch what they keep offline again.

## 1.11.0 (2026-12-07)

* Print labels on a Bluetooth label printer from the iPhone and iPad app (app 2.1.0, ADR-063): a Phomemo
  M110, M120 or M220, chosen once and remembered, with the same QR code or barcode, name and code as the PDF. New label
  sizes for those printers' rolls: 40 × 30 and 50 × 30 mm. In the app, Create printable PDF opens the phone's own viewer
  with Print and Share (it used to leave the page behind it stuck). On a phone, Items has Select, to label or change
  several items at once.
* iPhone widgets (app 2.1.0, ADR-059): stock health, changes waiting to send and what's running low, on
  the Home Screen and the Lock Screen. They show the numbers the app last fetched from the new `GET /api/v1/summary`
  (read scope) and are updated whenever the app opens, syncs or refreshes in the background.
* The help guides, the public site and the App Store and Google Play artwork show 1.10's screens: Home with Needs you,
  Counts with how counting is going, the shorter Reports page and Settings in groups.

## 1.10.0 (2026-12-07)

* Home says what needs you (ADR-060). Under the job buttons, **Needs you** lists counts to review, counts left open a
  week or more or past due, stock changes and orders waiting for approval, late deliveries, overdue check-outs and pick
  lists, and how many items are low or out, each with how long it has waited. Beside it, stock health with Items and
  inventory value. How counting is going (the last count, count freshness, the next schedule) moved to Counts; your
  favorites are a filter on Items and, with recently viewed items, on Search before you type.
* Every site now agrees with Home about what's low. A site with no minimums of its own says "No minimums here"
  instead of a green "Nothing below a minimum"; a line above the sites gives the same low and out totals as Home; and
  the Total column flags items that are low against their own minimum. An item's page says its own minimum is for all
  locations together.
* Each business sees what it uses (ADR-062). Reports lists the six most teams use first, the purchase order, check-out
  and job reports only when those are on, and the rest under More reports. Settings is four groups, with a section
  menu on phones. Help shows the guides for the modules you use, and the crew screens get their own guides first.
  Till sales imports and sizes and colours are offered where the business sells over a counter. Kits give examples in
  your business's words, and Archived items is for people who manage items.
* Receiving lists only what's still expected, and one at a time walks only those lines. Lines already here in full are
  folded under "Already received", for anything extra; an order with nothing left says so.
* Late purchase orders, deliveries and pick lists are marked as late, and purchase orders have a Late filter. Counts
  left open a week or more say when they started.
* "Done counting" stays a quiet button until everything is counted, and counting one at a time no longer shows
  "Saved" twice.
* Once someone approves, rejects or cancels a stock change or a purchase order, the approval notifications about it are
  marked read for everyone.
* Crew Home: the Count button stands out only when there's a count to do, and expired lots are listed under "Use or
  throw out first".
* One name for one thing: the people who borrow equipment are **Borrowers** (your team stays in Settings › People),
  checking in a delivery is **Receive** (Check in is for tools coming back), and Locations' button to compare sites is
  **Every site**, like the page it opens.
* The public site leads with "your first count is your setup", and Open source and What's new move to the footer.
* The public site and the "Phones, tablets and computers" guide say the iPhone app is on the App Store (Android isn't on
  Google Play yet). Crew-button lists include Count. Someone signed in sees "Open the app" instead of "Start free", and
  the demo buttons open the shared demo account where there's no demo site.
* iPhone and iPad app (next App Store version): on an iPad in landscape the tabs are a sidebar, as on a computer;
  in portrait and Split View they're the bar along the top (ADR-061).
* Fixes: a raw `{"…" => "…"}` in the Reports guide; folder names breaking mid-word on Items; tag names squeezed on a
  phone; long item names clipped on Use stock and Log waste; the count review's filters wrapping on a phone; Save
  settings covering text; API paths breaking mid-word; reports lighting up two sidebar entries; Activity's location
  filter out of order. What to reorder's button says how many ticked rows it will order.

## 1.9.2 (2026-12-07)

* The help guides and the public site show the new look, with counting, receiving and picking one at a time on a
  phone. Their captions and text match the pictures, the help quotes the offline banner as it is now, and a new help
  screenshot shows receiving a delivery on a phone.

## 1.9.1 (2026-12-07)

* Signing out could do nothing in a browser where another Magpie tab, or a page opened earlier, still had this
  device's offline data open (possible since 1.8.0). Each page now lets go of that data when another wants to delete
  it, and Sign out always goes ahead: if it can't check for changes that haven't been sent yet, it asks first.

## 1.9.0 (2026-12-07)

* A new look (ADR-056): white and cool grey with Magpie teal instead of cream, in light and dark mode, with rounded
  headings on Apple devices. The app icon sits on a white tile, and the launch screens, browser colours and emails
  follow. Nothing to change when updating.
* Home starts with what you need to do: big buttons to count, move, receive, and use or write off, each shown when your
  role and features allow; a stock-health ring (healthy, low, out, no minimum) that opens each group; and a line from
  the magpie about what needs attention. Crew screens get a Count button too.
* Counting one item at a time (ADR-057, ADR-058): a tally clicker with the number at the top and the buttons at the
  bottom, where a thumb rests: +1 for each one you see, −1, +10 and −10, a ribbed wheel to drag, and tapping the
  number to type it. Packs count one of the pack chosen. Phones and tablets start one at a time; computers open on the
  list, which works as before. Each press gives a light buzz, and a click sound can be turned on.
* Finishing a count works with no connection: it waits on the device behind what was counted and is sent once
  (ADR-057). Finishing shows a receipt of what you counted, how long it took and the differences in plain words (on a
  blind count, only for people who approve counts).
* Receiving a delivery and picking work one line at a time with the same clicker on phones and tablets. What's clicked
  goes into the receipt, or is recorded as a pick, just as typing does; picking stops at what's requested. After the
  last line, Finish shows what's left with Add to stock or Complete pick list (ADR-058).
* The magpie speaks: the offline banner is calm blue with the magpie and says whether there's no signal or a weak one,
  and the offline page and the main empty states have the magpie too.
* A good scan with the camera open stamps "Scanned" on the picture.
* Security: websocket-driver 0.9.2, for CVE-2026-144293 and CVE-2026-144294.
* The iPhone app's own colours, icon and launch screen follow in version 2.0.1 on the App Store.

## 1.8.2 (2026-12-04)

* On a weak signal, screens that work offline no longer hang waiting for the server: if it hasn't answered within 3
  seconds, the copy kept on the device is shown, as it would be with no signal, and what you record waits on the
  device until it can be sent. Pages that need a connection keep waiting for it (ADR-054).

## 1.8.1 (2026-12-04)

* The installed web app on an iPhone: the first time camera access was allowed, the camera preview could stay black
  (scanning still worked) until the app was opened again. The preview now starts again once the permission prompt
  has gone.

## 1.8.0 (2026-12-04)

* Checking things out and back in works with no connection: lend to a team member, a contact, someone new or a job,
  and check in from the kept check-in page; both wait on the device until they can be sent. Serial-numbered items
  still need a connection (ADR-053).

* Picking works with no connection: open pick lists are kept on the device, picks (typed or scanned) and completing
  the list wait there, and they're applied in order once the connection is back. Serial-numbered items still need a
  connection (ADR-052).

* Checking a delivery in works with no connection: *Delivery arrived* and the receiving screen of each order on its
  way open offline, and the receipt waits on the device until it can be received, with the same checks as online
  (ADR-051).

* Adding and editing items work with no connection: name, SKU, barcodes (typed or scanned), folder, description,
  minimum and reorder quantity, and for a new item its unit and starting stock. The item shows on the device straight
  away and can be moved or used before there's signal. When someone else changed the same field meanwhile, theirs is
  kept and *Waiting to send* says what you entered; everything else you changed is applied (ADR-050).

* Moving stock, logging waste or damage, using stock (on a job too), updating a quantity and restocking a van work
  with no connection, in a browser, the installed web app and the iOS and Android apps. Each change is saved on the
  device, counts in what it shows straight away, and is sent once the connection is back. A line under the offline
  banner says how many wait, and *Waiting to send* lists them, with anything Magpie couldn't apply and why (ADR-049).
* Using stock on a job from the native apps' offline queue now records the job.
* Help: a new guide, *Working without a connection*. *Counting without a connection* now says what works offline since
  1.7.0 (switching places, searching, tabs and every line).

## 1.7.0 (2026-12-04)

* Counting offline works in the iOS and Android apps. Before, the iPhone app kept nothing on the phone, and in both
  apps any tap with no connection showed *You're offline*. Now a count opened online opens again offline, and a page
  that isn't kept on the device shows the counts that are (ADR-047).
* Offline, every tab, place, search and line of a count works, in a browser and the installed web app too. Before,
  only the views opened online did, up to the first 100 lines, and a count reopened offline showed quantities from when
  it was opened, not what had been counted since.
* Camera scanning works offline in browsers without a built-in barcode reader (Safari on an iPhone, for one) even if
  the camera was never opened online.
* Items work offline: the list, searching it (by barcode too), its filters, and any item's page with what's on hand
  and where. Each phone or browser keeps the items, places and stock its person works with (every item in a business
  with up to 5,000, otherwise those stocked where they work) and keeps it up to date while there's a connection
  (ADR-048). The offline page links to them.
* Signing out also removes the counts kept on the device for offline use, as it already did entries waiting to be sent.

## 1.6.1 (2026-12-03)

* Roles can't be changed in the demo account, only opened to see what they allow: a custom role's name is shown to
  everyone who signs in to it (ADR-046).

## 1.6.0 (2026-12-03)

* A demo account on magpieinventory.com, for anyone who wants a look before signing up and for the app stores'
  reviewers: `demo@example.com`, password `demo123`, shown on the sign-in page with a button that opens it. It's a
  small hardware business with example stock and counts. Everyone shares it, so a banner says so, and it starts over
  every night at 3am Eastern. Anything that could lock others out, reach real people or show one visitor's uploads to
  everyone is turned off for it, and nobody can delete it. Only with `DEMO_ACCOUNT=1`, so self-hosted copies never
  get it (ADR-046).
* Deleting an organization also deletes the files of its exports and imports. Before, they stayed on the server.

## 1.5.1 (2026-12-03)

* Security: Rack 3.2.9, which fixes a way to tie up the server with a crafted file upload (GHSA-58mf-c3jj-277p).
  Nothing else changes.

## 1.5.0 (2026-12-03)

* Counting offline in a browser or the installed web app: a count you tap into is saved on the device too, so it
  opens again with no connection. Before, only a count loaded in full was, so coming back to the app offline usually
  showed *You're offline*. That page now lists the counts saved on the device, to carry on with. Entries waiting on
  the device are sent within seconds of the connection coming back; before, a failed first try waited 15 seconds.

## 1.4.1 (2026-12-03)

* The repository has a code of conduct, a contributing guide, an accessibility statement (`ACCESSIBILITY.md`: what
  Magpie works with, its known limitations and how to report a barrier), and issue and pull request templates. The
  app itself is unchanged.

## 1.4.0 (2026-12-02)

* The Terms of Service set two ages: 18, or the age of majority, to sign up on your own or create an organization,
  and 16 to be invited to work in one, such as a café's weekend staff. Accepting an invitation says so above the button.
  Approved by a lawyer.
* The public site's menu has What's new, and the footers show the version a copy runs, linked to it. The full menu
  now starts at 1024px wide, with the menu button below that: between 768px and about 950px it used to run off the
  screen.

## 1.3.0 (2026-12-02)

* Export everything means everything: one ZIP file with the inventory workbook, a CSV file for every kind of
  record (counts, purchase orders, receipts, pick lists, jobs, check-outs, comments, the audit log and the rest) and
  every photo and file uploaded, with a README. It's for people who can see every place and costs; anyone else who can
  export gets the workbook of what they can see, as before. Before, it was only the workbook.
* Deleting your account removes your signed-in devices, with their IP addresses and browsers, instead of only signing
  them out, and the photo straight away. The only owner of an organization makes someone else an owner or deletes it
  first, even when nobody else is in it; before, such an organization was left with nobody who could manage or delete
  it. Signed-out devices are forgotten after 30 days.
* Where there are Terms and a Privacy Policy (`PUBLIC_SITE=1` or `LEGAL_PAGES=1`), the notice that you agree to them
  sits just above **Create account**, and now also above **Accept invitation**. Each account records which version of
  the Terms it accepted and when (`users.terms_version`, `users.terms_accepted_at`).
* "Source code" links to the source of the exact version a copy runs (its release tag), as the AGPL asks, and What's
  new links each release to its own. A copy that sets `SOURCE_CODE_URL` to its own repository links there as before.

## 1.2.0 (2026-12-02)

* What's new, at `/releases`, lists each release's notes, and the version a copy runs is shown there and at the foot
  of Help. It's linked from the footers of the public site and the sign-in pages. The version comes from a `VERSION`
  file, which a release changes along with this changelog.

## 1.1.1 (2026-12-02)

* `/docs/api/openapi.yaml` and `.json` work: 1.1.0's image left out the file they're made from, so both gave a server
  error.
* With error emails on (`SOLIDERRORS_SEND_EMAILS`), an error emails once when it's new and again only if it comes
  back after being marked fixed. Before, every occurrence sent an email.

## 1.1.0 (2026-12-02)

* The API has an OpenAPI 3.1 description: every endpoint, field, error and webhook, at `/docs/api/openapi.yaml`
  (and `.json`) on each copy, with that copy's address filled in. Load it into an API tool or a client generator.
  The tests check every API response against it, so it stays true.
* Offline sync: an operation without an id (or with one over 100 characters) is rejected on its own. Before, it
  failed the whole batch with a server error.
* Photos and other image variants keep working with image_processing 2, which no longer brings in ruby-vips: the app
  now depends on ruby-vips itself. Updated gems include puma 8.1.3, stripe 21.1.0 and aws-sdk-s3 1.246.0.
* The public site (`PUBLIC_SITE=1`) says it's open source: an `/open-source` page, a badge beside the logo, a FAQ
  answer about running your own copy, and an open source row in the comparison. The beta is for the hosted service;
  a copy on your own server is free under the AGPL, beta or not.
* The Terms of Service no longer forbid copying or changing the software, which the AGPL allows: they cover the
  service, and section 11 says the software is open source. Dated 2026-12-02.

## 1.0.1 (2026-12-01)

* A copy tried over plain HTTP (`FORCE_SSL=false`) works again: signing up created the account but the page never
  moved on, and the same went for every form. The browser was told to switch to HTTPS, which that copy doesn't have.
  "Remember me" now works there too.

## 1.0.0 (2026-11-30)

The first public release, open source under the AGPL-3.0.

* Inventory counting for teams with stock in more than one place: several people count at once, also without signal;
  differences are reviewed before stock changes; each count records how accurate the records were.
* Around counting: items, places, stock movements, labels, approvals, check-outs, jobs, purchase orders, pick lists,
  alerts, reports, imports (including Sortly and Trakr exports), an API and webhooks. On the web and as an
  installable app; the iOS and Android shells in `native/` aren't in the app stores yet.
* Run your own copy with Docker (`self-hosting/install.sh`, docs/SELF_HOSTING.md): automatic HTTPS, nightly backups,
  images for Intel/AMD and ARM. A copy opens on sign-in, and after its first account people join by invitation.
