# The public site's words (ADR-036): the home page's features and one page per
# kind of business, each matched to a demo business (Demo::BUSINESSES) and to
# the business type it signs up as (Organizations::Presets). Every screenshot
# is captured from the real app (script/marketing_screenshots.rb), and every
# sentence describes something the product does today.
module Marketing
  Shot = Data.define(:name, :alt, :phone)
  Section = Data.define(:title, :body, :points, :shot)
  # search_title and search_description are what search results and link previews show: the words people search for
  # ("restaurant inventory app"), where the page's own heading says it in the business's words.
  Industry = Data.define(:slug, :name, :short, :icon, :use_case, :demo, :headline, :search_title, :search_description, :intro,
                         :sections, :also)

  def self.shot(name, alt, phone: false) = Shot.new(name, alt, phone)

  # What a public page says about the product in search results and link previews when it doesn't say more itself.
  DESCRIPTION = "Inventory for teams with stock in more than one place: count together, move before you buy, and give " \
                "frontline staff simple screens.".freeze

  INDUSTRIES = [
    Industry.new(
      slug: "maintenance-stores", name: "Maintenance stores & parts rooms", short: "Thousands of parts across stores, yards and service trucks.",
      icon: "building-warehouse", use_case: "warehouse", demo: "kestrel",
      headline: "Every part, at every site, with numbers you can trust.",
      search_title: "Maintenance store and parts room inventory software",
      search_description: "Count parts a shelf at a time, together on phones, even offline. Move parts between stores, yards and service trucks before you buy, then order, approve and receive.",
      intro: "See it in Kestrel Steel, a demo heavy-equipment parts store with 30,000 parts, a tool crib, field service trucks and two months of history.",
      sections: [
        Section.new("Count a shelf at a time, all year",
                    "Cycle counts on a schedule, spot checks when something happens, and blind counts so people count what's really there. Every finished count records how accurate it was.",
                    [ "Count schedules and cycle counts", "Blind counts", "Accuracy by site, month by month" ],
                    shot("counts", "The Counts page: a spot check in progress, 108 of 216 counted, then how counting is going: the last count 97.3 percent accurate and how recently everything was counted.")),
        Section.new("Count on a phone, together",
                    "A counter that clicks, with a scanner built in. Scan a part to find it and count it, then press +1 for the rest. One press reads one barcode, so nothing is counted twice, and in the iPhone app the volume buttons pull the trigger. It saves as you go, keeps counting without signal, and stock that moves during the count is accounted for.",
                    [ "Several people count at once", "Works without signal", "Differences reviewed before stock changes" ],
                    shot("count-scan-phone", "Counting on a phone with the scanner open: a part's barcode under the red line in the counter's camera window, the scan counted and saved, and +1 and SCAN under it.", phone: true)),
        Section.new("Move before you buy",
                    "What to reorder looks at every site first. Stock another place can spare is moved, and only the rest becomes a purchase order.",
                    [ "Minimums for each site, van or shelf", "Moves suggested before purchases", "Draft orders by vendor" ],
                    shot("reorder", "What to reorder: two moves from the stores to field service trucks, then items to buy, grouped by vendor.")),
        Section.new("Order, approve, receive",
                    "Purchase orders with approval limits and partial deliveries. Lots and serial numbers are checked in as they arrive.",
                    [ "Approval limits", "Partial deliveries", "Lots and serial numbers on receiving" ],
                    shot("purchase-orders", "Purchase orders by status: one waiting for approval, others approved, ordered or partly received.")),
        Section.new("Know who has the tools",
                    "Check tools out to a person, with a due date. What's overdue is easy to see.",
                    [ "Check out to people and contractors", "Due dates and overdue", "Serial-numbered tools" ],
                    shot("checkouts", "Check-outs: tools out to people, each with its due date, several overdue."))
      ],
      also: [ "Approvals for stock changes", "Audit log", "Valuation, usage and inactive inventory reports", "Labels with QR codes" ]
    ),
    Industry.new(
      slug: "cafes-restaurants", name: "Cafés & restaurants", short: "Daily counts, waste and deliveries.",
      icon: "coffee", use_case: "cafe", demo: "cafe",
      headline: "Daily counts, waste and deliveries, on the phones your staff already have.",
      search_title: "Restaurant and café inventory app for counts and waste",
      search_description: "Daily counts, waste and deliveries on the phones your staff already have. Crew see only today's jobs, and the first lot to expire is used first.",
      intro: "See it in Corner Café: an owner who sees everything, and crew who see only their day's jobs.",
      sections: [
        Section.new("A Home your crew understand",
                    "Crew screens show today's counts, big buttons for their everyday jobs, and what to use first before it expires. No costs, reports or settings in the way.",
                    [ "Today's counts", "Use these first, before they expire", "In your words, not inventory jargon" ],
                    shot("cafe-today", "The crew Home on a phone: a count to do, buttons for Count, Log waste, Delivery arrived, Move stock and Find an item, and oat milk to use first.", phone: true)),
        Section.new("Waste logged in seconds",
                    "Expired, went bad, spilled or made wrong. Pick the item, tap why and how many, and the first lot to expire is chosen for them.",
                    [ "Scan, search or tap a usual item", "Lots chosen first-to-expire", "Waits for approval if you want it to" ],
                    shot("cafe-waste", "Log waste on a phone: oat milk, four reasons as big buttons, how many, where, and which lot.", phone: true)),
        Section.new("What waste costs you",
                    "Every write-off with who, when and why, added up at cost by reason. Export it as CSV, Excel or PDF.",
                    [ "By reason, item, place and person", "Valued at cost", "Exports" ],
                    shot("cafe-waste-report", "The waste report: what was thrown out, why and by whom, with the value written off by reason."))
      ],
      also: [ "Blind counts by default for crew", "Delivery arrived", "Use-by dates on lots", "Moves between kitchen, bar and storage", "Purchase orders" ]
    ),
    Industry.new(
      slug: "plumbing-hvac-electrical", name: "Plumbing, HVAC & electrical", short: "Parts on the van, parts on the job.",
      icon: "truck", use_case: "trades", demo: "plumbing",
      headline: "Every van stocked, every part on the job.",
      search_title: "Van stock app for plumbing, HVAC and electrical",
      search_description: "Every van stocked and every part on the job: technicians log parts used against the job, restock the van in one pass, and use kits for the jobs they do every week.",
      intro: "See it in Northside Plumbing: a shop, two vans, and technicians on the simple screens.",
      sections: [
        Section.new("Technicians get a few big buttons",
                    "Count, Use on a job, Restock my van, Check out a tool and Find an item. That's their Home, on any phone.",
                    [ "Simple screens for technicians", "Same app for the office", "Buttons set by your business type" ],
                    shot("trades-today", "The technician Home on a phone: Count, Use on a job, Restock my van, Check out a tool and Find an item.", phone: true)),
        Section.new("Parts used, against the job",
                    "Scan or search the part, by name, barcode or any of its part numbers, and add the work order number. Bring back what wasn't used. The usage report shows what went on each job.",
                    [ "A job reference on each part", "Other part numbers in search", "Brought back unused" ],
                    shot("trades-use", "Use on a job on a phone: a copper elbow with how many, from where and the job reference RO 4512.", phone: true)),
        Section.new("Restock the van in one pass",
                    "Each van has its own minimums. Restock my van lists what's short and where there's spare, and moves it in a tap.",
                    [ "Minimums per van", "From the place with the most spare", "Move one line or all" ],
                    shot("trades-restock", "Restock my van on a phone: three items under the van's minimums, with how many to move from the shop.", phone: true)),
        Section.new("Kits for the jobs you do every week",
                    "A water heater install, a service call: set up what it always uses once, and every part comes out in one tap.",
                    [ "All or nothing", "Change amounts when a job is different", "First lot to expire" ],
                    shot("trades-kits", "Use on a job on a phone: the water heater install kit, two ball valves, thread tape and four copper elbows, ready to use.", phone: true))
      ],
      also: [ "Tool check-outs with due dates", "Usage by job reference", "Purchase orders", "Counts for vans and the shop", "Labels with QR codes" ]
    ),
    Industry.new(
      slug: "salons-spas", name: "Salons & spas", short: "Back-bar use and retail stock.",
      icon: "scissors", use_case: "salon_spa", demo: "salon",
      headline: "Back-bar products used per service, and retail stock that matches the till.",
      search_title: "Salon and spa inventory for back bar and retail",
      search_description: "Back-bar products used per service with service recipes, stylists on simple screens, and retail stock that matches the till with sales uploaded from it.",
      intro: "See it in Bloom Salon & Spa: a back bar, a retail shelf, and stylists on the simple screens.",
      sections: [
        Section.new("Stylists see their day",
                    "Count, Use for a service, Log waste, Delivery arrived and Find an item, on the phone in their pocket.",
                    [ "Simple screens for staff", "Owners see everything", "Products tracked in ml or g" ],
                    shot("salon-today", "The stylist Home on a phone: Count, Use for a service, Log waste, Delivery arrived and Find an item.", phone: true)),
        Section.new("Service recipes",
                    "A full colour takes 60 ml of colour and 90 ml of developer. Tap the kit, change an amount if this client was different, and it all comes off stock.",
                    [ "Kits for each service", "Amounts in the product's own unit", "Expiry dates on lots" ],
                    shot("salon-kit", "Use for a service on a phone: the Full colour kit, 60 ml of colour and 90 ml of developer, from the back bar.", phone: true)),
        Section.new("Retail sales from the till",
                    "Upload the items-sold report from your till. Items are matched by SKU, barcode or name, you check the preview, then it comes off stock.",
                    [ "Square, Shopify, Lightspeed, Clover or any CSV", "Preview before anything changes", "Returns go back in" ],
                    shot("salon-sales", "A sales import preview: shampoo and mask sold from the retail shelf, and a gift card that didn't match an item."))
      ],
      also: [ "Waste log", "Use-by dates", "Purchase orders", "Counts", "Low stock alerts" ]
    ),
    Industry.new(
      slug: "clothing-shoe-stores", name: "Clothing & shoe stores", short: "Every size and colour, at every store.",
      icon: "shirt", use_case: "apparel", demo: "clothing",
      headline: "Every size and colour, at every store.",
      search_title: "Clothing and shoe store inventory by size and colour",
      search_description: "Every size and colour at every store, as a grid. Upload your till's sales to take them off stock, and give store staff simple screens.",
      intro: "See it in Thread & Co: a store and stockroom, with a tee in four sizes and three colours.",
      sections: [
        Section.new("Sizes and colours as a grid",
                    "Add a product in every size and colour at once, each with its own SKU and barcode. See stock as a grid for any store, type starting stock straight in, and add a size when it arrives.",
                    [ "Up to three options, like size and width", "Own SKU, barcode and minimum each", "Shopify product exports import as they are" ],
                    shot("clothing-grid", "A product grid: Classic tee by size down and colour across, with totals.")),
        Section.new("Sales from your till, off stock",
                    "Upload the till's items-sold report. Variations like \"M, Black\" find the right size and colour; anything that doesn't match is listed.",
                    [ "Square, Shopify, Lightspeed, Clover or any CSV", "Preview before anything changes", "Not enough on hand? It says so" ],
                    shot("clothing-sales", "A sales import preview: two tee sizes matched and a gift card that didn't match an item.")),
        Section.new("Store staff on simple screens",
                    "Count, Delivery arrived, Move stock, Damaged or missing and Find an item.",
                    [ "Damaged and lost written off with a reason", "Moves between stores", "Scan with the phone's camera" ],
                    shot("clothing-today", "The store staff Home on a phone: Count, Delivery arrived, Move stock, Damaged or missing and Find an item.", phone: true))
      ],
      also: [ "Counts by scanning barcodes", "Minimums per store", "Purchase orders", "Damaged and lost report", "Import from a spreadsheet or Shopify" ]
    ),
    Industry.new(
      slug: "tools-equipment", name: "Tools & equipment", short: "Who has what, and where it is.",
      icon: "wrench", use_case: "tools_equipment", demo: "hardware",
      headline: "Know where every tool is, and who has it.",
      search_title: "Tool tracking app: where every tool is and who has it",
      search_description: "Every tool and piece of equipment, in the shop or on a truck. Check tools out to people with due dates, and see who has what until it's back.",
      intro: "See it in Demo Hardware Co, and in Kestrel Steel's tool crib.",
      sections: [
        Section.new("Every tool, wherever it is",
                    "In the shop or on a truck, with what it's worth and how many you should keep. Update or move it from the same page.",
                    [ "Stock in every place", "Value and minimums", "Serial numbers for single tools" ],
                    shot("tools-item", "An item on a phone: a cordless drill, 5 on hand, 4 in the shop and 1 on a truck.", phone: true)),
        Section.new("Check-outs with due dates",
                    "Check a tool out to a person and it shows here until it's back. Kestrel Steel's tool crib, in the demo.",
                    [ "To your team or contractors", "Overdue at a glance", "Returned in good order, or not" ],
                    shot("checkouts", "Check-outs in Kestrel Steel's tool crib: tools out to people, several overdue."))
      ],
      also: [ "Serial numbers", "Labels with QR codes", "Consumables alongside tools", "Counts" ]
    )
  ].freeze

  # The home page's product tour (ADR-038): one tab each, a real desktop
  # screenshot, sometimes a phone beside it, and where to read more on /features.
  Tour = Data.define(:tab, :icon, :title, :body, :points, :shot, :phone, :anchor)
  FEATURES = [
    Tour.new(tab: "Counting", icon: "clipboard-check", title: "Count together, even offline",
             body: "A counter that clicks and a scanner with a trigger. Scan to find an item, press +1 for the rest: one press reads one barcode, so nothing is counted twice. Everyone's counts land in one place, new barcodes keep their counts until you name them, and stock only changes after you review the differences.",
             points: [ "Scan to find, click to count", "Start before your item list exists", "Blind counts and count schedules" ],
             shot: shot("counts", "The Counts page: a spot check in progress, 108 of 216 counted, then how counting is going: the last count 97.3 percent accurate and how recently everything was counted."),
             phone: shot("count-scan-phone", "Counting on a phone with the scanner open: a part's barcode under the red line in the counter's camera window, the scan counted and saved, and +1 and SCAN under it.", phone: true),
             anchor: "counting"),
    Tour.new(tab: "Reordering", icon: "cart", title: "Move before you buy",
             body: "What to reorder looks at every site first. Stock another place can spare is moved, and only the rest becomes a purchase order, grouped by vendor.",
             points: [ "Minimums for each site, van or shelf", "Moves suggested before purchases", "Draft orders by vendor" ],
             shot: shot("reorder", "What to reorder: two moves from the stores to field service trucks, then items to buy, grouped by vendor."),
             phone: nil, anchor: "ordering-and-receiving"),
    Tour.new(tab: "Purchase orders", icon: "file", title: "Order, approve, receive",
             body: "Purchase orders with approval limits and partial deliveries. Lot numbers, expiry dates and serial numbers are checked in as they arrive.",
             points: [ "Approval limits", "Partial and short deliveries", "Purchase orders as PDFs" ],
             shot: shot("purchase-orders", "Purchase orders by status: one waiting for approval, others approved, ordered or partly received."),
             phone: nil, anchor: "ordering-and-receiving"),
    Tour.new(tab: "Check-outs", icon: "log-out", title: "Know who has the tools",
             body: "Check tools out to a person, with a due date. What's overdue is easy to see, and returns can be partial and record the condition.",
             points: [ "To your team or contractors", "Due dates and overdue", "Serial-numbered tools" ],
             shot: shot("checkouts", "Check-outs: tools out to people, each with its due date, several overdue."),
             phone: nil, anchor: "check-outs-and-kits"),
    Tour.new(tab: "Reports", icon: "chart", title: "Reports you can act on",
             body: "How accurate each site has been, what was used and what sat still, what it's all worth, and what was written off. Download any of them as CSV, Excel or PDF.",
             points: [ "Accuracy trend by site", "Stock usage and inactive inventory", "Valuation, waste and write-offs" ],
             shot: shot("accuracy", "The accuracy trend report: overall accuracy 95.9 percent, month by month for the stores."),
             phone: nil, anchor: "reports-and-alerts"),
    Tour.new(tab: "Sizes & colours", icon: "layout-grid", title: "Every size and colour, as a grid",
             body: "Add a product in every size and colour at once, each with its own SKU and barcode, see stock as a grid for any store, and type starting stock straight in.",
             points: [ "Up to three options, like size and width", "Own SKU, barcode and minimum each", "Shopify product exports import as they are" ],
             shot: shot("clothing-grid", "A product grid: Classic tee by size down and colour across, with totals."),
             phone: nil, anchor: "items")
  ].freeze

  # Under the hero: plain facts about the product, never customer numbers.
  def self.facts = [
    [ "wifi-off", "Counts keep working without signal" ],
    [ "layout-grid", "#{Organizations::Presets::ALL.size} business types, set up for you" ],
    [ "upload", "Imports from Sortly, Trakr and Shopify" ],
    [ "history", "Every change recorded, none edited" ],
    [ "check-circle", "Checked against WCAG 2.2 AA" ]
  ]

  # Where stock records usually go wrong, and what the product does about it.
  PROBLEMS = [
    [ "clipboard-check", "The sheet says 12. The shelf says 4.",
      "Counts are reviewed before stock changes, recounts happen when something's off, and every count records how accurate it was." ],
    [ "arrow-right-left", "One site runs out while another has plenty.",
      "What to reorder looks at every site first and suggests moving what another place can spare before you buy." ],
    [ "users", "The people doing the work get the hardest screens.",
      "Frontline staff get a Home with big buttons for their everyday jobs, in your business's words." ],
    [ "history", "Nobody knows who changed what.",
      "Every change is recorded with who, when and why, and can't be edited. Mistakes are reversed, not erased." ]
  ].freeze

  # How a new organization gets going.
  STEPS = [
    [ "layout-grid", "Choose your kind of business", "Places, categories and staff screens are set up to match. Change any of it later." ],
    [ "scan", "Count what's on the shelves", "Click +1 or pull the scanner's trigger. Barcodes it doesn't know keep their counts until you name them, so the first count builds your list." ],
    [ "users", "Invite your team", "Give each person a role and keep them to their own sites. Frontline staff get simple screens." ],
    [ "cart", "Set minimums, then reorder", "Each place keeps its own minimums. Moves come first, then purchase orders by vendor." ]
  ].freeze

  # The frontline band: crew Homes from three demo businesses.
  CREW = [
    [ "Crew at Corner Café", shot("cafe-today", "The crew Home on a phone: a count to do, buttons for Count, Log waste, Delivery arrived, Move stock and Find an item, and oat milk to use first.", phone: true) ],
    [ "Technician at Northside Plumbing", shot("trades-today", "The technician Home on a phone: Count, Use on a job, Restock my van, Check out a tool and Find an item.", phone: true) ],
    [ "Stylist at Bloom Salon & Spa", shot("salon-today", "The stylist Home on a phone: Count, Use for a service, Log waste, Delivery arrived and Find an item.", phone: true) ]
  ].freeze

  # Security and data, in plain words (docs/SECURITY.md, the Privacy Policy).
  TRUST = [
    [ "history", "Every change recorded", "Who did it, when and why. Records can't be edited; mistakes are reversed, not erased." ],
    [ "check-circle", "Approvals when you want them", "Stock changes and purchase orders can wait for an approver, above a limit if you like." ],
    [ "lock", "People kept to their sites", "Roles decide what each person can do, and costs stay hidden from roles that don't need them." ],
    [ "shield", "Two-step sign-in", "With every signed-in device listed, and any of them signed out from your account." ],
    [ "key", "Support only with your consent", "Our staff can only look into an organization when an owner allows it, for up to 7 days." ],
    [ "eye-off", "No trackers", "No analytics or advertising scripts, on this site or in the app." ],
    [ "download", "Your data stays yours", "Export everything whenever you like: every record, photo and file, with an Excel workbook of your inventory." ],
    [ "code", "Open source", "The code is public under the AGPL: see exactly how it works, or run your own copy." ]
  ].freeze

  # Questions people ask before signing up. Every answer is true of the
  # product today; the price only while the beta runs (ADR-037).
  def self.faq
    [
      ([ "How much does it cost?",
         "Nothing during the beta, with every feature and no limits on items, places or people. When paid plans arrive for the hosted service, every owner gets at least #{Beta.notice_days} days' notice by email, and nothing is charged unless you choose a plan. Running it on your own server is free under the AGPL." ] if Beta.enabled?),
      [ "Do I need a barcode scanner?",
        "No. When you count, the counter has a scanner built in: point the phone's camera, press SCAN, and it reads one barcode. Everywhere else any phone's camera scans barcodes and QR codes in the browser, and a hand scanner that types what it scans works too." ],
      [ "Is there an app to download?",
        "On iPhone and iPad, yes: Magpie is on the App Store. On Android and computers it runs in the browser and can be added to the home screen like an app; it isn't on Google Play yet." ],
      [ "What if there's no signal in the stockroom?",
        "Counting keeps working: counts are saved on the device and sent when the connection is back." ],
      [ "Can I bring the list I already have?",
        "Yes. Upload a spreadsheet, or the export from Sortly, Trakr or Shopify as it is. Columns are matched for you, and you check the totals before anything is added. No list yet? Your first count builds it." ],
      [ "Can I keep staff to their own site?",
        "Yes. People can be limited to the places they work, roles decide what they can do, and costs are hidden from roles that don't need them." ],
      [ "Can I run it on my own server?",
        "Yes. #{Brand.name} is open source under the AGPL, and its GitHub repository has a guide to installing it on your own server with Docker. Or use it here, and we'll run it for you." ],
      [ "What happens to my data if I leave?",
        "Export everything whenever you like: every record, photo and file, in one ZIP with an Excel workbook of your inventory. If an owner deletes the organization, it's kept for 14 days in case that was a mistake, and owners are emailed a link to export everything first." ],
      [ "Is it accessible?",
        "It's built to WCAG 2.2 AA and checked automatically on every screen, in light and dark, down to the smallest phone." ]
    ].compact
  end

  # Everything else, briefly.
  MORE = [
    [ "barcode", "Barcodes and QR labels", "Scan with the counter's trigger, a phone camera or a hand scanner, and print labels." ],
    [ "calendar", "Lots and expiry dates", "First to expire is picked first, with warnings before stock expires." ],
    [ "key", "Serial numbers", "Track single tools and units through receiving, moves and check-outs." ],
    [ "log-out", "Check-in and check-out", "Who has what, and when it's due back." ],
    [ "box", "Kits", "Service recipes and job kits, taken out in one tap." ],
    [ "layout-grid", "Sizes and colours", "Every variant its own item, shown as a grid." ],
    [ "upload", "Imports", "Spreadsheets, Sortly, Trakr and Shopify exports, and till sales." ],
    [ "users", "Roles and approvals", "Permissions by role, people kept to their own sites, and approvals for stock changes and orders." ],
    [ "shield", "Audit log and two-step sign-in", "Every stock change is recorded and can't be edited." ],
    [ "zap", "API and webhooks", "Connect your own systems." ]
  ].freeze

  # Every shipped feature, by area, for /features (ADR-033 to ADR-036); nothing
  # partial or planned.
  FEATURE_GROUPS = [
    [ "Counting", "clipboard-check", [
      [ "Count what you choose", "Everything, a place, a category or chosen items, with no limit on lines." ],
      [ "Count together", "Several people at once, each person's counts kept, progress live for everyone." ],
      [ "A counter that clicks", "One item at a time on a hand tally clicker: +1 for each one you see, −1, ten at a time, or type the number." ],
      [ "A scanner with a trigger", "The camera is built into the counter. One press reads one barcode and counts it, and +1 counts the rest. In the iPhone app the volume buttons pull the trigger." ],
      [ "Saves as you go", "Every tap and scan is saved at once. The last scan shows its saved tick, with Undo beside it." ],
      [ "Count without signal", "Counts save on the device and send when the connection is back." ],
      [ "Your first count builds your list", "Unknown barcodes keep their counts until you name them." ],
      [ "Blind counts", "Counters don't see what's expected, so they count what's there." ],
      [ "Work doesn't stop", "Stock received or moved during a count is accounted for." ],
      [ "Review before stock changes", "Every difference decided first, recounts when something's off." ],
      [ "Schedules and cycle counts", "Daily, weekly or monthly, least recently counted first." ],
      [ "Accuracy", "Recorded for every count, and a month-by-month trend by site." ],
      [ "Count freshness", "What's been counted lately and what hasn't, on Home." ],
      [ "Count in packs", "Count \"3 cases of 12\" and get 36." ],
      [ "From a count to an order", "Turn what a count found short into purchase orders." ]
    ] ],
    [ "Items", "package", [
      [ "Everything about an item", "Photos, files, SKU, several barcodes, other part numbers, cost and price." ],
      [ "Sizes and colours", "Each variant its own item, made in one go, shown as a grid by store." ],
      [ "Categories and tags", "Organise the list however you like, with categories inside categories." ],
      [ "Custom fields", "Text, numbers, dates, checkboxes, dropdowns, links, phone numbers and email addresses." ],
      [ "Units and packs", "Each, kilograms, litres or your own, with cases and boxes for counting and ordering." ],
      [ "Bulk changes", "Tick several items to set a category, tags, minimum or vendor, or archive them." ],
      [ "History", "Every change to an item, by whom and when." ],
      [ "Fast search", "By name, SKU, barcode, serial or part number, even with tens of thousands of items." ]
    ] ],
    [ "Places and sites", "map-pin", [
      [ "Places inside places", "Warehouse, aisle, shelf, bin, vans and job sites, as deep as you need." ],
      [ "One item, many places", "Stock kept per place, totalled for the item." ],
      [ "Minimums for each place", "A van, a store or a shelf can each have its own." ],
      [ "Every site at once", "Stock by site, and moves suggested before purchases." ],
      [ "Place labels", "Scan a shelf to see what's on it." ]
    ] ],
    [ "Stock changes", "arrow-right-left", [
      [ "Add, remove or correct", "With a reason, including waste, damage and loss." ],
      [ "Move", "Between any two places, with lots and serial numbers." ],
      [ "Approvals", "Stock changes can wait for an approver, above a limit if you like." ],
      [ "Nothing is lost", "Every change is recorded and can't be edited; mistakes are reversed, not erased." ],
      [ "Use on a job or for a service", "Kits take out everything a job or service uses in one tap. Trades can add a job reference." ],
      [ "Restock a van", "What's under its minimums, from where there's spare." ]
    ] ],
    [ "Ordering and receiving", "cart", [
      [ "What to reorder", "From minimums, minus what's on order and what another place can spare." ],
      [ "Purchase orders", "Drafts, approvals with limits, ordering, receiving and closing." ],
      [ "Partial and short deliveries", "Receive what came; what's short stays open or is closed short." ],
      [ "Lots and serials on arrival", "Lot numbers, expiry dates and serial numbers checked in as they arrive." ],
      [ "Vendors", "With their part numbers, and purchase orders as PDFs." ]
    ] ],
    [ "Lots, expiry and serials", "calendar", [
      [ "Lots and expiry dates", "Warnings before stock expires, and the first to expire picked first." ],
      [ "Serial numbers", "Single tools and units tracked through receiving, moves, check-outs and counts." ]
    ] ],
    [ "Check-outs and kits", "briefcase", [
      [ "Check-in and check-out", "To people, with due dates, overdue, partial returns and condition." ],
      [ "Kits", "Service recipes and job kits." ]
    ] ],
    [ "Frontline staff", "users", [
      [ "Simple screens", "A Home with today's counts and big buttons for their everyday jobs." ],
      [ "Buttons for the job", "Log waste, use stock, deliveries, moves, restocking and tools, as your kind of business needs." ],
      [ "Your business's words", "Waste for cafés, damaged or missing for shops, use on a job for technicians." ],
      [ "Set up for your business", "Fourteen business types, each with its own places, categories and staff screens." ]
    ] ],
    [ "Scanning and labels", "scan", [
      [ "Phone camera and hand scanners", "Scan in the browser, or with any scanner that types." ],
      [ "Barcode formats", "UPC, EAN, Code 128, QR and more; UPC-A and EAN-13 are treated as the same code." ],
      [ "Labels", "QR codes or barcodes on Avery sheets or label printer rolls, as PDFs." ]
    ] ],
    [ "Reports and alerts", "chart", [
      [ "Reports", "Six: inventory on hand, valuation, low and out of stock, stock movements (with transfers, waste and write-offs), count accuracy and differences, and stock usage and inactive inventory. Purchase order and check-out reports when you use them." ],
      [ "Saved views and exports", "Save any report's filters; download as CSV, Excel or PDF." ],
      [ "Stock health", "Healthy, low, out and no minimum, on Home." ],
      [ "Alerts", "Low and out of stock, expiring lots, overdue check-outs and counts, in the app or by email, straight away or as a daily, weekly or monthly summary." ]
    ] ],
    [ "Imports and connections", "upload", [
      [ "Spreadsheets", "Columns matched for you, places found or made, a preview with totals, and problem rows to download." ],
      [ "From Sortly, Trakr and Shopify", "Their exports import as they are." ],
      [ "Sales from your till", "Items-sold reports from Square, Shopify, Lightspeed, Clover or any CSV." ],
      [ "API and webhooks", "A REST API and signed webhooks to connect your own systems." ],
      [ "Full export", "Everything as an Excel workbook." ]
    ] ],
    [ "Team, security and data", "shield", [
      [ "Roles", "Built-in and your own, with costs hidden from roles that don't need them." ],
      [ "Kept to their sites", "People can be limited to the places they work." ],
      [ "Several organizations", "Switch between them with one login." ],
      [ "Two-step sign-in and an audit log", "Sign-in sessions you can see and end, and a record of who did what." ],
      [ "Support only with your consent", "Support staff can only look in when the owner allows it." ],
      [ "Your data stays yours", "Kept if a plan lapses, and exported before an organization closes." ],
      [ "Open source", "AGPL-3.0: read the code, or run your own copy on your own server." ]
    ] ],
    [ "Any device", "layout-grid", [
      [ "Phones, tablets and computers", "The iPhone and iPad app, or the browser on anything else, installed to the home screen like an app." ],
      [ "Light and dark", "Follows the device, or choose." ],
      [ "Accessible", "Every screen checked automatically against WCAG 2.2 AA, in light and dark." ]
    ] ]
  ].freeze

  # Magpie, Sortly and Trakr side by side, for /compare (ADR-036). From
  # research of their public websites and help centres (Sortly 2026-11-11,
  # Trakr 2026-11-23), paraphrased. :yes and :no are documented; :unknown is "not in
  # their public documentation"; a note qualifies the answer. Rows where they
  # are ahead are included.
  COMPARED_ON = { "Sortly" => "November 11, 2026", "Trakr" => "November 23, 2026" }.freeze
  # The "Open source" row comes from each company's terms of service, read on this date.
  TERMS_READ_ON = "November 30, 2026"
  COMPARISON = [
    [ "Counting", [
      [ "Start a count on the web and on a phone", [ :yes ], [ :unknown ], [ :partial, "Phone only" ] ],
      [ "Lines in one count", [ :yes, "No set limit" ], [ :partial, "Up to 250" ], [ :unknown ] ],
      [ "Several people count the same items", [ :yes, "Every person's counts kept" ], [ :yes ], [ :partial, "The newest count wins" ] ],
      [ "Blind counts", [ :yes ], [ :unknown ], [ :no ] ],
      [ "Recounts", [ :yes ], [ :yes ], [ :no ] ],
      [ "Stock that moves during a count", [ :yes, "Accounted for" ], [ :partial, "Flagged" ], [ :no, "Not accounted for" ] ],
      [ "First count before your item list exists", [ :yes, "Unknown barcodes kept to name" ], [ :unknown ], [ :no ] ],
      [ "Count accuracy over time", [ :yes, "Per count and by month" ], [ :unknown ], [ :partial, "Per count" ] ],
      [ "Count freshness", [ :yes ], [ :unknown ], [ :yes ] ],
      [ "Counting without signal", [ :yes, "Automatic" ], [ :partial, "Turn sync off first" ], [ :yes ] ],
      [ "Count in cases and packs", [ :yes ], [ :unknown ], [ :yes ] ]
    ] ],
    [ "Stock and sites", [
      [ "Reports and Home across every site at once", [ :yes ], [ :unknown ], [ :no, "One location at a time" ] ],
      [ "Minimums for each location", [ :yes ], [ :unknown ], [ :yes ] ],
      [ "Suggest moves before buying", [ :yes ], [ :unknown ], [ :unknown ] ],
      [ "Approvals for stock changes", [ :yes ], [ :unknown ], [ :no ] ],
      [ "Frontline staff screens by role", [ :yes ], [ :unknown ], [ :unknown ] ]
    ] ],
    [ "Ordering", [
      [ "Purchase orders", [ :yes ], [ :yes ], [ :no, "A reorder report to export" ] ],
      [ "Purchase order approvals", [ :yes ], [ :yes ], [ :no ] ],
      [ "Partial deliveries", [ :yes ], [ :yes ], [ :partial, "Separate receipts, added up by hand" ] ]
    ] ],
    [ "Tracking", [
      [ "Lots and expiry dates", [ :yes ], [ :no, "Date fields instead" ], [ :no ] ],
      [ "Serial numbers", [ :yes ], [ :no, "A workaround with unique codes" ], [ :yes ] ],
      [ "Sizes and colours", [ :yes ], [ :yes ], [ :unknown ] ],
      [ "Check-outs to people with due dates", [ :yes ], [ :no, "A workaround with folders" ], [ :unknown ] ]
    ] ],
    [ "Platform", [
      [ "API", [ :yes ], [ :yes ], [ :partial, "One key, 60 requests a minute" ] ],
      [ "Webhooks", [ :yes ], [ :yes ], [ :no ] ],
      [ "Two-step sign-in", [ :yes ], [ :unknown ], [ :no ] ],
      [ "Custom fields", [ :yes, "9 types" ], [ :yes, "12 types" ], [ :partial, "Two" ] ],
      [ "Alert summaries by email", [ :yes, "Daily, weekly or monthly" ], [ :unknown ], [ :yes ] ],
      [ "Data after you stop paying", [ :yes, "Kept, and exported before closing" ], [ :unknown ], [ :partial, "On request, for 14 days" ] ],
      [ "Open source", [ :yes, "AGPL-3.0, code published" ], [ :no, "Its terms forbid copying or changing it" ], [ :no, "Its terms forbid reverse engineering it" ] ]
    ] ],
    [ "Where they're ahead", [
      [ "Apps in the App Store and Google Play", [ :partial, "iPhone and iPad on the App Store; Android in the browser for now" ], [ :yes ], [ :yes ] ],
      [ "QuickBooks Online", [ :no, "Not yet" ], [ :yes ], [ :yes ] ],
      [ "Label designer and direct printing to label printers", [ :partial, "Printable labels" ], [ :partial, "Printable labels" ], [ :yes ] ],
      [ "RFID and scanner sleds", [ :no ], [ :unknown ], [ :yes ] ],
      [ "Scheduled report emails", [ :no, "Not yet" ], [ :yes ], [ :unknown ] ],
      [ "Slack and Teams alerts", [ :no ], [ :yes ], [ :unknown ] ],
      [ "Sign in with Google or Apple", [ :no ], [ :unknown ], [ :yes, "On the web" ] ]
    ] ]
  ].freeze

  def self.find(slug) = INDUSTRIES.find { |industry| industry.slug == slug.to_s }

  # The iPhone and iPad app's App Store listing (ADR-055), for search engines' structured data.
  APP_STORE_URL = "https://apps.apple.com/app/id6742420624".freeze

  # The picture a link to a public page shows in a chat, a post or an email (ADR-084): 1200 × 630, made from the real
  # app by script/share_cards.rb into app/assets/images/share/<key>.png. Each has a screenshot (shot) or a large icon.
  ShareCard = Data.define(:key, :eyebrow, :title, :body, :shot, :icon) do
    def alt = [ eyebrow, title, body ].compact.join(". ").gsub("..", ".")
  end

  def self.share_cards
    shots = (INDUSTRIES.flat_map { |i| i.sections.map(&:shot) } + FEATURES.map(&:shot)).index_by(&:name)
    dashboard = shot("dashboard", "The dashboard")
    count = shot("count-phone", "A count on a phone", phone: true)
    reorder = shot("reorder", "What to reorder")
    [
      ShareCard.new("home", nil, "Know what you have at every site, and trust the number.",
                    "Count together on any phone, even with no signal.", dashboard, nil),
      ShareCard.new("features", "Every feature", "Counting, sites, ordering, check-outs and scanning.",
                    "Simple screens for frontline staff, and reports for you.", count, nil),
      ShareCard.new("compare", "Compared", "#{Brand.name}, Sortly and Trakr, side by side.",
                    "Counting, sites, ordering and tracking, including where they're ahead.", reorder, nil),
      ShareCard.new("open-source", "Open source", "Inventory software you can run yourself.",
                    "AGPL. Use it here, or install it on your own server with Docker.", dashboard, nil),
      ShareCard.new("beta", "The beta", "Free during the beta.", "Every feature, no credit card.", count, nil),
      *INDUSTRIES.map { |i| ShareCard.new("for-#{i.slug}", "For #{i.name.downcase}", i.headline, nil, shots.fetch(i.sections.first.shot.name), nil) },
      ShareCard.new("help", "Help", "Step-by-step guides to every part of #{Brand.name}.", nil, nil, "help"),
      *HelpArticle::CHAPTERS.map { |c| ShareCard.new("help-#{c.key}", "Help", c.title, c.blurb, nil, c.icon) },
      ShareCard.new("releases", "What's new", "Every version of #{Brand.name}, newest first.", nil, nil, "sparkles"),
      ShareCard.new("legal", "Terms and privacy", "How #{Brand.name} works with you and your data.", nil, nil, "shield")
    ]
  end

  def self.share_card(key) = share_cards.find { |card| card.key == key.to_s }
end
