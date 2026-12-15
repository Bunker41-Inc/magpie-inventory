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
      icon: "wrench", use_case: "tools_equipment", demo: "kestrel",
      headline: "Know where every tool is, and who has it.",
      search_title: "Tool tracking app: where every tool is and who has it",
      search_description: "Every tool and piece of equipment, in the shop or on a truck. Check tools out to people with due dates, and see who has what until it's back.",
      intro: "See it in Kestrel Steel's tool crib: tools by serial number, checked out to the crew with due dates.",
      sections: [
        Section.new("Every tool, wherever it is",
                    "In the shop or on a truck, with what it's worth and how many you should keep. Update or move it from the same page.",
                    [ "Stock in every place", "Value and minimums", "Serial numbers for single tools" ],
                    shot("tools-item", "An item on a phone: a circular saw, 5 on hand, 4 at Ridgeline Builders and 1 on Truck 1.", phone: true)),
        Section.new("Check-outs with due dates",
                    "Check a tool out to a person and it shows here until it's back. Kestrel Steel's tool crib, in the demo.",
                    [ "To your team or contractors", "Overdue at a glance", "Returned in good order, or not" ],
                    shot("checkouts", "Check-outs in Kestrel Steel's tool crib: tools out to people, several overdue."))
      ],
      also: [ "Serial numbers", "Labels with QR codes", "Consumables alongside tools", "Counts" ]
    ),
    # The six below came with ADR-085, each from its own example business (db/seeds/industry_examples.rb).
    Industry.new(
      slug: "warehouses", name: "Warehouses", short: "Receiving, aisles, shelves and shipping.",
      icon: "box", use_case: "warehouse", demo: "warehouse",
      headline: "Know what's on every shelf, and where everything goes.",
      search_title: "Warehouse inventory app for receiving, put-away and counts",
      search_description: "Shelves inside aisles inside the warehouse. Floor staff check in deliveries, move stock from receiving to its shelf and count an aisle at a time on their phones.",
      intro: "See it in Harbour Supply Co.: receiving, an aisle of shelves, shipping, and floor staff on the simple screens.",
      sections: [
        Section.new("Floor staff get a few big buttons",
                    "Count, Delivery arrived, Move stock and Find an item. That's their Home, on any phone, and nothing else gets in the way.",
                    [ "Simple screens for floor staff", "Same app for the office", "Scan with the phone's camera" ],
                    shot("warehouse-today", "The floor staff Home on a phone: Count, Delivery arrived, Move stock and Find an item.", phone: true)),
        Section.new("From receiving to the shelf",
                    "What came in waits at receiving. Move it to its aisle and shelf in one step, and the move is recorded with who did it and when.",
                    [ "Places inside places: aisles, shelves, bins", "Lots and serial numbers move with the stock", "Every move recorded" ],
                    shot("warehouse-move", "Move stock on a phone: 250 shipping boxes from Receiving to Aisle 1, Shelf B.", phone: true)),
        Section.new("Count an aisle at a time",
                    "Count a place, a category or chosen items, on a schedule, least recently counted first. Several people count at once, and stock received or moved during the count is accounted for.",
                    [ "Count schedules and cycle counts", "Blind counts", "Accuracy by month" ],
                    shot("counts", "The Counts page: a spot check in progress, 108 of 216 counted, then how counting is going: the last count 97.3 percent accurate and how recently everything was counted."))
      ],
      also: [ "Shelf labels with QR codes", "Lots and expiry dates", "Purchase orders and partial deliveries", "Minimums for each shelf", "Import from a spreadsheet" ]
    ),
    Industry.new(
      slug: "construction", name: "Construction", short: "Tools and materials on trucks and job sites.",
      icon: "helmet", use_case: "construction", demo: "construction",
      headline: "Tools and materials on every truck and job site, and who has them.",
      search_title: "Construction inventory and tool tracking app",
      search_description: "Check tools out to your crew with a due date, log materials used against each job, and see stock in the yard, on every truck and at every job site.",
      intro: "See it in Ridgeline Builders: a yard, a truck, a job site, and a field crew on the simple screens.",
      sections: [
        Section.new("The field crew get a few big buttons",
                    "Count, Use on a job, Check out a tool, Return a tool and Find an item, on the phone in their pocket.",
                    [ "Simple screens for the crew", "Owners see everything", "Buttons set by your business type" ],
                    shot("construction-today", "The field crew Home on a phone: Count, Use on a job, Check out a tool, Return a tool and Find an item.", phone: true)),
        Section.new("Tools out, with a due date",
                    "Pick the tool, who's taking it and when it's due back. It shows as out until it's returned, overdue when it's late, and returns can record the condition it came back in.",
                    [ "To your crew or subcontractors", "Overdue at a glance", "Serial numbers for single tools" ],
                    shot("construction-checkout", "Check out on a phone: a rotary hammer drill from the yard, who's taking it, and due back in a week.", phone: true)),
        Section.new("Materials used against the job",
                    "Screws, anchors and lumber taken from the truck or the yard, with the job they went to. Bring back what wasn't used, and the usage report shows what went on each job.",
                    [ "A job reference on each use", "Brought back unused", "Stock on trucks and job sites" ],
                    shot("construction-use", "Use on a job on a phone: deck screws from Truck 1, for the job Lot 14 framing.", phone: true))
      ],
      also: [ "Usage by job reference", "Minimums for each truck", "Moves between the yard and job sites", "Labels with QR codes", "Counts" ]
    ),
    Industry.new(
      slug: "auto-repair-shops", name: "Auto repair & body shops", short: "Parts on the repair order.",
      icon: "car", use_case: "auto_repair", demo: "auto",
      headline: "Every part on the repair order, and a parts room you can trust.",
      search_title: "Auto repair shop parts inventory app",
      search_description: "Technicians find parts by any part number and log them against the repair order. Check in parts deliveries as they arrive, and count the parts room on a phone.",
      intro: "See it in Eastside Auto & Body: a parts room, the bays and a paint booth, and technicians on the simple screens.",
      sections: [
        Section.new("Technicians get a few big buttons",
                    "Count, Use on a job, Delivery arrived and Find an item. That's their Home, on any phone.",
                    [ "Simple screens for technicians", "Same app for the front office", "Check out shop tools too, if you turn it on" ],
                    shot("auto-today", "The technician Home on a phone: Count, Use on a job, Delivery arrived and Find an item.", phone: true)),
        Section.new("Parts on the repair order",
                    "Search by name, barcode or any of a part's numbers, and add the RO number. Bring back what wasn't used, and the usage report shows what went on each job.",
                    [ "Other part numbers in search", "A job reference on each part", "Brought back unused" ],
                    shot("auto-use", "Use on a job on a phone: front brake pads from the parts room, for RO 2291.", phone: true)),
        Section.new("Parts deliveries checked in",
                    "Add each part and how many came. Today's deliveries are listed with who checked them in and when.",
                    [ "Checked in on a phone", "Purchase orders, if you use them", "Lots and serial numbers on arrival" ],
                    shot("auto-delivery", "Delivery arrived on a phone: front brake rotors and oil filters checked in to the parts room today.", phone: true))
      ],
      also: [ "Fluids in litres", "Kits for common jobs", "Minimums for the parts room", "Labels with QR codes", "Usage by job reference" ]
    ),
    Industry.new(
      slug: "retail-stores", name: "Shops & retail stores", short: "The floor, the back room and the till.",
      icon: "cart", use_case: "retail", demo: "retail",
      headline: "Stock that matches the till, on the floor and in the back room.",
      search_title: "Retail inventory app for small shops",
      search_description: "Upload your till's sales to take them off stock, give store staff simple screens for deliveries, moves and damaged stock, and count by scanning barcodes.",
      intro: "See it in Maple & Main Gifts: a sales floor, a back room, and store staff on the simple screens.",
      sections: [
        Section.new("Sales from your till, off stock",
                    "Upload the till's items-sold report. Items are matched by SKU, barcode or name, you check the preview, and anything that didn't match is listed.",
                    [ "Square, Shopify, Lightspeed, Clover or any CSV", "Preview before anything changes", "Returns go back in" ],
                    shot("retail-sales", "A sales import preview: mugs and candles sold from the sales floor, and gift wrap that didn't match an item.")),
        Section.new("Store staff on simple screens",
                    "Count, Delivery arrived, Move stock, Damaged or missing and Find an item.",
                    [ "Moves from the back room to the floor", "Scan with the phone's camera", "In your words, not inventory jargon" ],
                    shot("retail-today", "The store staff Home on a phone: Count, Delivery arrived, Move stock, Damaged or missing and Find an item.", phone: true)),
        Section.new("Damaged or missing, with a reason",
                    "Pick the item, tap Damaged or Lost, and say how many and where. Every write-off is kept with who, when and why, and added up at cost.",
                    [ "Damaged and lost report", "Valued at cost", "Waits for approval if you want it to" ],
                    shot("retail-damaged", "Damaged or missing on a phone: a maple leaf mug, Damaged or Lost, how many and where.", phone: true))
      ],
      also: [ "Counts by scanning barcodes", "Minimums for the floor and the back room", "Purchase orders", "Sizes and colours", "Import from a spreadsheet or Shopify" ]
    ),
    Industry.new(
      slug: "office-supplies", name: "Office supplies", short: "A supply closet that doesn't run out.",
      icon: "file", use_case: "office_supplies", demo: "office",
      headline: "Know what's in the supply closet before it runs out.",
      search_title: "Office supply inventory tracking app",
      search_description: "Staff log what they take on a simple screen, minimums show what's running low, and the shopping list says how much paper, toner or coffee to buy.",
      intro: "See it in Summit Office: a supply closet with minimums, and staff on the simple screens.",
      sections: [
        Section.new("A shopping list from your minimums",
                    "What's low or out, and how much to buy. Tick each item as it goes in the basket, then add what you bought in one go.",
                    [ "Minimums for each item", "Low stock alerts by email", "Purchase orders when you need them" ],
                    shot("office-shopping", "The shopping list: coffee pods, copy paper and toner under their minimums, with how many to buy.")),
        Section.new("Staff take what they need",
                    "Pick the item, how many and from where. It comes off stock straight away, so the shopping list stays right.",
                    [ "Scan, search or tap the item", "Brought back unused", "Every change recorded" ],
                    shot("office-use", "Use stock on a phone: a toner cartridge from the supply closet.", phone: true)),
        Section.new("A Home with four buttons",
                    "Count, Use stock, Delivery arrived and Find an item. No costs, reports or settings in the way.",
                    [ "Simple screens for staff", "Managers see everything", "Several offices, if you have them" ],
                    shot("office-today", "The staff Home on a phone: Count, Use stock, Delivery arrived and Find an item.", phone: true))
      ],
      also: [ "Check-outs for laptops and shared equipment", "Counts", "Several offices", "Labels with QR codes", "Exports" ]
    ),
    Industry.new(
      slug: "small-business", name: "Small businesses", short: "Start with what's on your shelves.",
      icon: "building-store", use_case: "small_business", demo: "small",
      headline: "Inventory for a small business, starting with what's on your shelves.",
      search_title: "Simple inventory app for small businesses",
      search_description: "Start from your spreadsheet or your first count, keep products and supplies in one list, and give staff simple screens on the phones they already have.",
      intro: "See it in Juniper Candle Co.: products and supplies in one list, a spreadsheet to bring in, and staff on the simple screens.",
      sections: [
        Section.new("Bring your spreadsheet",
                    "Upload it as it is. Columns are matched for you, places are found or made, and you check the totals before anything is added.",
                    [ "Problem rows to download and fix", "Sortly, Trakr and Shopify exports too", "Nothing added until you say so" ],
                    shot("small-import", "A spreadsheet import preview: three new items, no problems, and 384 to add, worth $389.40.")),
        Section.new("Or let your first count build the list",
                    "Scan what's on the shelves. Barcodes it doesn't know keep their counts until you name them, so the count builds your item list.",
                    [ "Scan with the phone's camera", "Counts keep working without signal", "Several people count at once" ],
                    shot("count-scan-phone", "Counting on a phone with the scanner open: a part's barcode under the red line in the counter's camera window, the scan counted and saved, and +1 and SCAN under it.", phone: true)),
        Section.new("Staff on simple screens",
                    "Count, Delivery arrived, Move stock, Damaged or lost and Find an item, on the phones they already have.",
                    [ "Roles decide what each person can do", "Costs hidden from roles that don't need them", "In your words, not inventory jargon" ],
                    shot("small-today", "The staff Home on a phone: Count, Delivery arrived, Move stock, Damaged or lost and Find an item.", phone: true))
      ],
      also: [ "Products and supplies in one list", "Low stock alerts", "Sales from your till", "A shopping list, or purchase orders", "Labels with QR codes" ]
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
        "No. When you count, the counter has a scanner built in: point the phone's camera, press SCAN, and it reads one barcode. Everywhere else any phone's camera scans barcodes and QR codes in the browser, and Magpie also takes scans from a hand scanner that types what it scans." ],
      [ "Is there an app to download?",
        "Yes: Magpie is on the App Store for iPhone and iPad, and on Google Play for Android. On a computer it runs in the browser, and it can be installed or added to the home screen like an app." ],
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
      [ "Count freshness", "What's been counted lately and what hasn't, on Counts." ],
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
      [ "Phone camera and hand scanners", "Scan in the browser, or with a hand scanner that types." ],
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
      [ "Phones, tablets and computers", "The iPhone, iPad and Android apps, or the browser on anything else, installed to the home screen like an app." ],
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
      [ "Apps in the App Store and Google Play", [ :yes, "iPhone, iPad and Android" ], [ :yes ], [ :yes ] ],
      [ "API", [ :yes ], [ :yes ], [ :partial, "One key, 60 requests a minute" ] ],
      [ "Webhooks", [ :yes ], [ :yes ], [ :no ] ],
      [ "Two-step sign-in", [ :yes ], [ :unknown ], [ :no ] ],
      [ "Custom fields", [ :yes, "9 types" ], [ :yes, "12 types" ], [ :partial, "Two" ] ],
      [ "Alert summaries by email", [ :yes, "Daily, weekly or monthly" ], [ :unknown ], [ :yes ] ],
      [ "Data after you stop paying", [ :yes, "Kept, and exported before closing" ], [ :unknown ], [ :partial, "On request, for 14 days" ] ],
      [ "Open source", [ :yes, "AGPL-3.0, code published" ], [ :no, "Its terms forbid copying or changing it" ], [ :no, "Its terms forbid reverse engineering it" ] ]
    ] ],
    [ "Where they're ahead", [
      [ "QuickBooks Online", [ :no, "Not yet" ], [ :yes ], [ :yes ] ],
      [ "Label designer and direct printing to label printers", [ :partial, "Printable labels" ], [ :partial, "Printable labels" ], [ :yes ] ],
      [ "RFID and scanner sleds", [ :no ], [ :unknown ], [ :yes ] ],
      [ "Scheduled report emails", [ :no, "Not yet" ], [ :yes ], [ :unknown ] ],
      [ "Slack and Teams alerts", [ :no ], [ :yes ], [ :unknown ] ],
      [ "Sign in with Google or Apple", [ :no ], [ :unknown ], [ :yes, "On the web" ] ]
    ] ]
  ].freeze

  # Open source inventory software side by side, for /open-source-inventory-software (ADR-096). From each project's
  # own website, documentation, README and store listings, read on OPEN_SOURCE_COMPARED_ON; licences from each
  # repository. The same answers as COMPARISON: :unknown is "not in their public documentation". Odoo is its open
  # source edition, Community; where only Enterprise has something, the note says so.
  OPEN_SOURCE_COMPARED_ON = "December 14, 2026"
  OpenSourceProject = Data.define(:name, :fits, :site, :sources)
  OPEN_SOURCE_PROJECTS = [
    OpenSourceProject.new("InvenTree", "Parts management and stock control, with part tracking and plugins.", "https://inventree.org/", [
      "https://github.com/inventree/InvenTree", "https://docs.inventree.org/en/latest/start/", "https://docs.inventree.org/en/latest/stock/",
      "https://docs.inventree.org/en/latest/stock/adjust/", "https://docs.inventree.org/en/latest/barcodes/", "https://docs.inventree.org/en/latest/app/",
      "https://apps.apple.com/app/inventree/id1581731101" ]),
    OpenSourceProject.new("Odoo Community", "A suite of business apps, CRM and accounting among them, with Inventory as one app.", "https://www.odoo.com/", [
      "https://github.com/odoo/odoo", "https://www.odoo.com/page/editions", "https://www.odoo.com/app/inventory", "https://www.odoo.com/pricing",
      "https://www.odoo.com/documentation/20.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management/count_products.html",
      "https://www.odoo.com/documentation/20.0/applications/inventory_and_mrp/inventory/warehouses_storage/inventory_management/warehouses.html",
      "https://www.odoo.com/documentation/20.0/applications/general/offline_mode.html", "https://hub.docker.com/_/odoo" ]),
    OpenSourceProject.new("ERPNext", "A whole ERP, with accounting and manufacturing beside stock.", "https://frappe.io/erpnext", [
      "https://github.com/frappe/erpnext", "https://frappe.io/erpnext/pricing", "https://frappe.io/erpnext/mobile",
      "https://frappe.io/blog/announcements/introducing-frappe-mobile", "https://docs.frappe.io/erpnext/user/manual/en/stock-reconciliation",
      "https://docs.frappe.io/erpnext/user/manual/en/warehouse", "https://docs.frappe.io/erpnext/user/manual/en/stock/articles/track-items-using-barcode",
      "https://github.com/frappe/frappe_docker" ]),
    OpenSourceProject.new("Snipe-IT", "IT asset management: equipment and software licences, assigned to people and audited.", "https://snipeitapp.com/", [
      "https://github.com/grokability/snipe-it", "https://snipeitapp.com/features", "https://snipeitapp.com/pricing",
      "https://snipe-it.readme.io/docs/snipe-it-mobile", "https://snipe-it.readme.io/docs/docker" ]),
    OpenSourceProject.new("HomeBox", "Inventory and organization for the things in a home.", "https://homebox.software/", [
      "https://github.com/sysadminsmedia/homebox", "https://homebox.software/en/", "https://homebox.software/en/quick-start/install/",
      "https://homebox.software/en/user-guide/locations/", "https://homebox.software/en/user-guide/tips-tricks/" ]),
    OpenSourceProject.new("OpenBoxes", "Warehouse and inventory management, first built for medical supplies and used in healthcare facilities.", "https://openboxes.com/", [
      "https://github.com/openboxes/openboxes", "https://openboxes.com/features/", "https://openboxes.com/pricing/",
      "https://help.openboxes.com/article/485-perform-cycle-count", "https://docs.openboxes.com/en/latest/admin-guide/installation/" ])
  ].freeze
  # Magpie first, then OPEN_SOURCE_PROJECTS in order.
  OPEN_SOURCE_COMPARISON = [
    [ "Running it", [
      [ "Licence", [ :yes, "AGPL-3.0" ], [ :yes, "MIT" ], [ :yes, "LGPL-3.0" ], [ :yes, "GPL-3.0" ], [ :yes, "AGPL-3.0" ], [ :yes, "AGPL-3.0" ], [ :yes, "EPL-1.0" ] ],
      [ "Hosted by the people who make it", [ :yes ], [ :no ], [ :partial, "Odoo Online runs the Enterprise edition" ], [ :yes, "Frappe Cloud" ], [ :yes ], [ :no ], [ :yes, "OpenBoxes Lift" ] ],
      [ "Installs with Docker", [ :yes, "One install script" ], [ :yes ], [ :yes, "An official image" ], [ :yes, "frappe_docker" ], [ :yes ], [ :yes ],
        [ :partial, "A separate repository, last changed May 2024" ] ]
    ] ],
    [ "Phones and counting", [
      [ "Apps in the App Store and Google Play", [ :yes, "They sign in to the hosted service only" ], [ :yes ], [ :no, "The mobile apps need Enterprise" ],
        [ :no, "Frappe withdrew its app in 2022" ], [ :partial, "In beta: Google Play, and TestFlight on iPhone" ], [ :unknown ], [ :unknown, "App code to build yourself" ] ],
      [ "Stock counts", [ :yes, "Several people at once" ], [ :yes, "A Count Stock action" ], [ :yes, "Physical inventory and cycle counts" ],
        [ :yes, "Stock reconciliation" ], [ :partial, "Audits of assets" ], [ :unknown ], [ :yes, "Cycle counts" ] ],
      [ "Counting with no connection", [ :yes, "In the browser and the apps" ], [ :unknown ], [ :unknown, "Offline barcode scanning is in Enterprise" ],
        [ :unknown ], [ :unknown ], [ :unknown ], [ :unknown ] ],
      [ "Barcodes with a phone's camera", [ :yes ], [ :yes, "In the app, or a webcam on the web" ], [ :no, "The Barcode app is in Enterprise" ],
        [ :unknown, "Hand scanners are documented" ], [ :yes, "In the beta app" ], [ :unknown, "A built-in QR code reader" ], [ :yes ] ],
      [ "Stock in several places", [ :yes, "Sites, with moves between them" ], [ :yes, "Nested locations" ], [ :yes, "Warehouses, with moves between them" ],
        [ :yes, "A tree of warehouses" ], [ :yes, "Locations for assets" ], [ :yes, "Nested locations" ], [ :yes, "Many facilities" ] ]
    ] ]
  ].freeze

  # Each of them on a page of its own, for people already looking for something else (ADR-085): /sortly-alternative and
  # /trakr-alternative. Every claim comes from COMPARISON (column is theirs in its rows) and the moving guides (help).
  Competitor = Data.define(:name, :slug, :site, :column, :adds, :ahead, :headline, :lede, :search_description, :help, :steps, :faq)
  COMPETITORS = [
    Competitor.new(
      name: "Sortly", slug: "sortly-alternative", site: "https://www.sortly.com/", column: 1,
      adds: [ "Counts of any size", "Blind counts", "Your first count before you have a list", "Approvals for stock changes", "Lots and expiry dates",
              "Serial numbers", "Check-outs with due dates", "Every site at once" ],
      ahead: "QuickBooks Online, Slack and Teams alerts, and scheduled report emails.",
      headline: "A Sortly alternative with lots, serial numbers and check-outs built in",
      lede: "Sortly and #{Brand.name} both keep track of stock from a phone. #{Brand.name} adds lots and expiry dates, serial numbers and check-outs with due dates, where Sortly uses date fields, unique codes and folders instead, and counts with no set limit on lines. Here's how they compare, including where Sortly is ahead.",
      search_description: "#{Brand.name} compared with Sortly: counts of any size, lots, serial numbers and check-outs built in, and where Sortly is ahead. Sortly exports import as they are.",
      help: "moving-from-sortly",
      steps: [
        [ "Export from Sortly", "Export your items to a CSV or Excel file. One export with all your folders is easiest." ],
        [ "Upload it as it is", "#{Brand.name} recognizes a Sortly export and matches its columns. Folders become places: a row in Shop and Shelf A lands in Shop › Shelf A." ],
        [ "Check the totals, then import", "Nothing is added until you've seen the totals and the rows with problems." ]
      ],
      faq: [
        [ "Can I bring my Sortly items across?",
          "Yes. Export your items from Sortly and upload the file as it is. #{Brand.name} recognizes it, matches the columns, turns folders into places, and shows the totals before anything is added." ],
        [ "Can several people count at the same time?",
          "Yes. Everyone's counts land in one count, each person's numbers are kept, and stock only changes after you review the differences." ],
        [ "Does it track lots, expiry dates and serial numbers?",
          "Yes. Lot numbers, expiry dates and serial numbers are checked in as stock arrives, the first lot to expire is picked first, and single tools and units are tracked through moves, check-outs and counts." ]
      ]
    ),
    Competitor.new(
      name: "Trakr", slug: "trakr-alternative", site: "https://trakrsuite.com/", column: 2,
      adds: [ "Purchase orders and approvals", "Lots and expiry dates", "Blind counts and recounts", "Every counter's numbers kept", "Reports across every site",
              "Webhooks", "Two-step sign-in" ],
      ahead: "QuickBooks Online, a label designer with direct printing, and RFID and scanner sleds.",
      headline: "A Trakr alternative with purchase orders, approvals and blind counts",
      lede: "Trakr and #{Brand.name} both count stock with a phone, even without signal. #{Brand.name} adds purchase orders with approvals, blind counts and recounts, keeps every counter's numbers instead of only the newest, and reports across every site at once. Here's how they compare, including where Trakr is ahead.",
      search_description: "#{Brand.name} compared with Trakr: purchase orders and approvals, blind counts and recounts, every counter's numbers kept, and where Trakr is ahead.",
      help: "moving-from-trakr",
      steps: [
        [ "Export from Trakr", "Export your products to Excel from Trakr's product catalog, one file for each location if you have several." ],
        [ "Upload it as it is", "#{Brand.name} recognizes a Trakr export and matches its columns. Storage paths become places, and count types become packs." ],
        [ "Count to get your quantities", "Trakr's product export has no quantities, so start a count and scan what's there, or import a file of quantities." ]
      ],
      faq: [
        [ "Can I bring my Trakr products across?",
          "Yes. Export your products to Excel from Trakr's product catalog and upload the file as it is. Storage paths become places and count types become packs. The export has no quantities, so a first count gets them in." ],
        [ "Does counting work without signal?",
          "Yes. Counts are saved on the device and sent when the connection is back." ],
        [ "Can I approve purchase orders before they go out?",
          "Yes. Purchase orders can wait for an approver, above a limit if you like, and deliveries can arrive in parts: what's short stays open or is closed short." ]
      ]
    )
  ].freeze

  def self.competitor(slug) = COMPETITORS.find { |c| c.slug == slug.to_s }

  # Where Magpie is made (ADR-089).
  MADE_IN = "Sault Ste. Marie, Ontario".freeze

  # A page for each city people search with (ADR-089): /inventory-software/<city>. Each says what's true there rather
  # than the same page with another name: the work that's common in that city, the business pages that fit it, how
  # help works (in person only in Sault Ste. Marie, by email elsewhere) and its own questions. No local customers,
  # offices or figures that aren't so. place and wikipedia name the city for search engines and AI assistants, so
  # Sault Ste. Marie, Ontario isn't taken for the one in Michigan.
  City = Data.define(:slug, :name, :place, :wikipedia, :search_title, :search_description, :headline, :lede, :visit,
                     :shot, :phone, :local_heading, :local, :industries, :faq)
  # How help works in every city but Sault Ste. Marie.
  HELP_BY_EMAIL = "Help is by email, from Bunker41 in Sault Ste. Marie: write to #{Brand.support_email}. Setting up is " \
                  "choosing your kind of business, then bringing your spreadsheet or counting what's on the shelves.".freeze
  CITIES = [
    City.new(
      slug: "sault-ste-marie", name: "Sault Ste. Marie", place: "Sault Ste. Marie",
      wikipedia: "https://en.wikipedia.org/wiki/Sault_Ste._Marie,_Ontario",
      search_title: "Inventory software in Sault Ste. Marie, made in the Soo",
      search_description: "Inventory software made in Sault Ste. Marie for shops, trades and parts rooms. Count together on any phone, even with no signal, with help in person to set it up.",
      headline: "Inventory software made in Sault Ste. Marie.",
      lede: "Keep count of stock in shops, kitchens, trucks, camps and parts rooms, on the phones your staff already have. #{Brand.name} is made in the Soo, and we'll come to you to help set it up.",
      visit: true,
      shot: shot("dashboard", "Home for Kestrel Steel: big buttons to carry on counting, move, receive and use stock, what needs you (approvals waiting, a late delivery, overdue check-outs), stock health and 30,000 items."),
      phone: shot("count-scan-phone", "Counting on a phone with the scanner open: a part's barcode under the red line in the counter's camera window, the scan counted and saved, and +1 and SCAN under it.", phone: true),
      local_heading: "Built for how the Soo works",
      local: [
        [ "building-warehouse", "Parts rooms and tool cribs",
          "Industrial maintenance shops and contractors keep thousands of parts and tools. Count a shelf at a time all year, and check tools out to people with a due date." ],
        [ "wifi-off", "Up Highway 17, out of range",
          "Camps, job sites and trucks outside town don't always have signal. Counts save on the phone as you go and send when you're back in range." ],
        [ "building-store", "Shops and restaurants",
          "Downtown on Queen Street or out on Great Northern Road: daily counts, waste and deliveries on staff phones, and your till's sales taken off stock." ],
        [ "truck", "Trades with vans",
          "Plumbers, electricians and HVAC technicians log parts against the job and restock the van in one pass, each van with its own minimums." ]
      ],
      industries: [
        [ "maintenance-stores", "Industrial maintenance and equipment shops with big parts rooms." ],
        [ "construction", "Builders with a yard, trucks and job sites across Algoma." ],
        [ "plumbing-hvac-electrical", "Vans out across the Soo and up the highway." ],
        [ "cafes-restaurants", "Kitchens with daily counts, waste and deliveries." ],
        [ "retail-stores", "Shops with a sales floor, a back room and a till." ]
      ],
      faq: [
        [ "Is #{Brand.name} made in Sault Ste. Marie?",
          "Yes. #{Brand.name} is made by Bunker41 Inc. in Sault Ste. Marie, Ontario." ],
        [ "Can someone help us set it up in person?",
          "Yes, in Sault Ste. Marie. Email #{Brand.support_email} and we'll arrange a time to come to your shop, yard or kitchen, set up your places and items with you, and run your first count with your staff." ],
        [ "Does counting work at camp or up the highway with no signal?",
          "Yes. Counts are saved on the phone as you go and sent when the connection is back." ]
      ]
    ),
    City.new(
      slug: "sudbury", name: "Sudbury", place: "Greater Sudbury",
      wikipedia: "https://en.wikipedia.org/wiki/Greater_Sudbury",
      search_title: "Inventory software in Sudbury for parts, tools and trucks",
      search_description: "Count parts on a phone with no signal, underground or out of town. Check tools out to crews and keep every service truck stocked. Made in Northern Ontario.",
      headline: "Inventory for Sudbury's parts rooms, tool cribs and service trucks.",
      lede: "Count thousands of parts on a phone, even where there's no signal, see who has which tool, and keep every truck stocked across a spread-out city. #{Brand.name} is made in Northern Ontario, in Sault Ste. Marie.",
      visit: false,
      shot: shot("counts", "The Counts page: a spot check in progress, 108 of 216 counted, then how counting is going: the last count 97.3 percent accurate and how recently everything was counted."),
      phone: shot("trades-restock", "Restock my van on a phone: three items under the van's minimums, with how many to move from the shop.", phone: true),
      local_heading: "Built for how Sudbury works",
      local: [
        [ "building-warehouse", "Parts rooms for mining supply and service",
          "Thousands of parts, each with several part numbers, and search finds any of them. Count a shelf, an aisle or everything, and every count records how accurate it was." ],
        [ "wifi-off", "Underground, or inside a steel building",
          "No signal doesn't stop a count. It saves on the phone as you go and sends when the connection is back, and several people can count at once." ],
        [ "log-out", "Tools out to crews and contractors",
          "Check a tool out to a person with a due date. What's overdue is easy to see, and serial-numbered tools are tracked one by one." ],
        [ "truck", "Trucks across a big city",
          "Each service truck has its own minimums. Restock my van lists what's short and where there's spare, and moves it in a tap." ]
      ],
      industries: [
        [ "maintenance-stores", "Mining supply and service shops with big parts rooms." ],
        [ "tools-equipment", "Tool cribs, and who has what." ],
        [ "plumbing-hvac-electrical", "Vans out from Lively to Val Caron." ],
        [ "construction", "Builders with a yard, trucks and job sites." ],
        [ "auto-repair-shops", "Garages and body shops logging parts against the repair order." ]
      ],
      faq: [
        [ "Does counting work underground or with no signal?",
          "Yes. Counts are saved on the phone as you go and sent when the connection is back. Several people can count the same place at once, and every person's counts are kept." ],
        [ "Can it handle thousands of parts with several part numbers each?",
          "Yes. Each item can have several barcodes and other part numbers, search finds any of them, and it stays fast with tens of thousands of items. The demo parts store has 30,000." ],
        [ "Can someone help us in Sudbury?",
          HELP_BY_EMAIL ]
      ]
    ),
    City.new(
      slug: "north-bay", name: "North Bay", place: "North Bay",
      wikipedia: "https://en.wikipedia.org/wiki/North_Bay,_Ontario",
      search_title: "Inventory software in North Bay for service trucks and shops",
      search_description: "Keep service trucks stocked for runs up Highway 11 and along 17, and see what's running low before parts take days to arrive. Made in Northern Ontario.",
      headline: "Inventory for North Bay businesses that cover the North.",
      lede: "Load every truck with what the jobs need before it leaves town, order before you run out when parts come from far away, and count on the phones your staff already have. #{Brand.name} is made in Northern Ontario, in Sault Ste. Marie.",
      visit: false,
      shot: shot("reorder", "What to reorder: two moves from the stores to field service trucks, then items to buy, grouped by vendor."),
      phone: shot("trades-today", "The technician Home on a phone: Count, Use on a job, Restock my van, Check out a tool and Find an item.", phone: true),
      local_heading: "Built for the Gateway to the North",
      local: [
        [ "truck", "Long runs on 11 and 17",
          "Service trucks leave North Bay for a day or more. Each truck has its own minimums, so it goes out loaded with what the jobs need, and parts used on the road are logged against the job." ],
        [ "cart", "Parts that take days to arrive",
          "When parts come from the south, running out costs days. Items under their minimum show on Home and in a low stock email, and What to reorder groups them by vendor." ],
        [ "barcode", "Serial numbers and lots on arrival",
          "Parts with serial numbers are tracked one by one, and lot numbers and expiry dates are recorded as each delivery is checked in." ],
        [ "wifi-off", "Lodges and camps on the lakes",
          "Lodges and outfitters around Lake Nipissing run kitchens and camp stores where signal is weak. Counts save on the phone and send when you're back in range." ]
      ],
      industries: [
        [ "maintenance-stores", "Equipment service shops with parts rooms and field trucks." ],
        [ "plumbing-hvac-electrical", "Vans that head up the highway for the day." ],
        [ "auto-repair-shops", "Truck and car repair, with parts on the repair order." ],
        [ "warehouses", "Distribution for the region, aisle by aisle." ],
        [ "cafes-restaurants", "Kitchens at restaurants, lodges and camps." ]
      ],
      faq: [
        [ "Can we keep trucks stocked for long trips out of town?",
          "Yes. Each truck is a place with its own minimums. Restock my van shows what to load from the shop, and technicians log the parts they use against the job." ],
        [ "Will it tell us what to order before we run out?",
          "Yes. Set a minimum for each item at each place. Anything below it shows on Home and in a low stock email, and What to reorder turns it into purchase orders grouped by vendor, with approval limits if you want them." ],
        [ "Can someone help us in North Bay?",
          HELP_BY_EMAIL ]
      ]
    ),
    City.new(
      slug: "barrie", name: "Barrie", place: "Barrie",
      wikipedia: "https://en.wikipedia.org/wiki/Barrie",
      search_title: "Inventory software in Barrie for trades, builders and shops",
      search_description: "Know which job site, truck or person has each tool, log materials against the job, and count on any phone, even up the 400 with no signal. Made in Ontario.",
      headline: "Inventory for Barrie's builders, trades and shops.",
      lede: "Know where every tool and box of materials is, from the yard to the job site, log what each job used, and count on the phones your crews already have. #{Brand.name} is made in Ontario, by Bunker41 in Sault Ste. Marie.",
      visit: false,
      shot: shot("checkouts", "Check-outs: tools out to people, each with its due date, several overdue."),
      phone: shot("construction-use", "Use on a job on a phone: deck screws from Truck 1, for the job Lot 14 framing.", phone: true),
      local_heading: "Built for a city that's still growing",
      local: [
        [ "helmet", "New subdivisions, new job sites",
          "Builders with sites across the city and out into Simcoe County keep tools and materials on trucks and sites. Each site is a place, so you can see what's where and move it in a tap." ],
        [ "log-out", "Tools that walk",
          "Check a tool out of the yard to whoever's taking it, with when it's due back. The overdue list shows who still has what before the next job starts." ],
        [ "wifi-off", "Up the 400 to cottage country",
          "Builds and renovations at cottages north of the city don't always have signal. Counts save on the phone as you go and send when you're back in range." ],
        [ "building-store", "Shops on Dunlop and Bayfield",
          "Downtown on Dunlop Street or out on Bayfield Street: counts, deliveries and damaged stock on staff phones, and your till's sales taken off stock." ]
      ],
      industries: [
        [ "construction", "New homes and renovations, with tools and materials on every truck." ],
        [ "tools-equipment", "Who has the saw, and when it's coming back." ],
        [ "plumbing-hvac-electrical", "Vans in new subdivisions and out to the cottages." ],
        [ "auto-repair-shops", "Garages and body shops, parts on every repair order." ],
        [ "retail-stores", "Shops downtown and along Bayfield." ],
        [ "cafes-restaurants", "Restaurants near the waterfront, with daily counts and waste." ]
      ],
      faq: [
        [ "Can we see which site, truck or person has each tool?",
          "Yes. The yard, each truck and each job site are places, and an item shows how many are at each. Tools checked out show who has them and when they're due back." ],
        [ "Can we log the materials each job used?",
          "Yes. Use on a job takes stock off the truck or site it came from, with the job's name or number, and a kit takes a whole set of parts off at once." ],
        [ "Can someone help us in Barrie?",
          HELP_BY_EMAIL ]
      ]
    ),
    City.new(
      slug: "toronto", name: "Toronto", place: "Toronto",
      wikipedia: "https://en.wikipedia.org/wiki/Toronto",
      search_title: "Inventory software for Toronto businesses with several sites",
      search_description: "See stock at every Toronto location at once, move what one site can spare before you buy, and count together on any phone, even in a basement with no signal.",
      headline: "Inventory for Toronto businesses with more than one location.",
      lede: "See stock at every site at once, move what one location can spare before you buy, and give staff simple screens on the phones they already have. #{Brand.name} is made in Ontario, by Bunker41 in Sault Ste. Marie.",
      visit: false,
      shot: shot("reorder", "What to reorder: two moves from the stores to field service trucks, then items to buy, grouped by vendor."),
      phone: shot("cafe-today", "The crew Home on a phone: a count to do, buttons for Count, Log waste, Delivery arrived, Move stock and Find an item, and oat milk to use first.", phone: true),
      local_heading: "Built for businesses across the city",
      local: [
        [ "map-pin", "Every location at once",
          "Home and reports cover every site across the city, each with its own minimums. People can be kept to the locations they work at." ],
        [ "arrow-right-left", "Move before you buy",
          "What to reorder looks at every location first. Stock another site can spare is moved, and only the rest becomes a purchase order." ],
        [ "wifi-off", "Basement stockrooms",
          "Counts keep working with no signal, saved on the phone and sent when you're back upstairs." ],
        [ "users", "Staff on simple screens",
          "Crew get a Home with big buttons for their everyday jobs, in your business's words, and costs stay hidden from roles that don't need them." ]
      ],
      industries: [
        [ "cafes-restaurants", "Several kitchens, with daily counts, waste and deliveries." ],
        [ "retail-stores", "Shops with a sales floor, a back room and a till." ],
        [ "clothing-shoe-stores", "Every size and colour at every store." ],
        [ "warehouses", "Receiving, aisles and shelves, anywhere in the GTA." ],
        [ "salons-spas", "Back-bar products and retail stock at each salon." ],
        [ "plumbing-hvac-electrical", "Vans out across the GTA." ]
      ],
      faq: [
        [ "Can we see every location's stock at once?",
          "Yes. Home and reports cover every site at once, each location keeps its own minimums, and people can be kept to the locations they work at." ],
        [ "Can stock move between our locations instead of being bought?",
          "Yes. What to reorder looks at every location first and suggests moving what another site can spare. Only the rest becomes a purchase order, grouped by vendor." ],
        [ "Can someone help us in Toronto?",
          HELP_BY_EMAIL ]
      ]
    ),
    City.new(
      slug: "ottawa", name: "Ottawa", place: "Ottawa",
      wikipedia: "https://en.wikipedia.org/wiki/Ottawa",
      search_title: "Inventory software in Ottawa for offices, labs and kitchens",
      search_description: "Have purchases approved before money is spent, check test gear out to engineers, log kitchen waste and keep a record no one can edit. Made in Ontario.",
      headline: "Inventory for Ottawa's offices, labs and kitchens.",
      lede: "Have purchases approved before money is spent, know who has each piece of equipment, and keep a record of every change that can't be edited. #{Brand.name} is made in Ontario, by Bunker41 in Sault Ste. Marie.",
      visit: false,
      shot: shot("purchase-orders", "Purchase orders by status: one waiting for approval, others approved, ordered or partly received."),
      phone: shot("office-use", "Use stock on a phone: a toner cartridge from the supply closet.", phone: true),
      local_heading: "Built for Ottawa, from Orléans to Kanata",
      local: [
        [ "check-circle", "Sign-off before spending",
          "Organizations that answer to a board or a funder can have purchase orders and stock changes wait for an approver, above a limit if you like." ],
        [ "wrench", "Labs and test gear in Kanata",
          "Tech companies keep components, spares and test equipment. Check gear out to an engineer with a due date, and track serial-numbered units one by one." ],
        [ "history", "A record that can't be edited",
          "Every change is recorded with who did it, when and why. Mistakes are reversed, not erased, so the history holds up when someone asks." ],
        [ "utensils", "Kitchens in the ByWard Market",
          "Waste logged with a tap and a reason, the first lot to expire used first, and a report of what was thrown out and what it cost." ]
      ],
      industries: [
        [ "office-supplies", "Supply rooms at offices and associations." ],
        [ "tools-equipment", "Test gear and equipment, and who has it." ],
        [ "cafes-restaurants", "Kitchens in the Market, on Elgin and in Westboro." ],
        [ "retail-stores", "Shops along Bank Street, from the Glebe to Centretown." ],
        [ "construction", "Builders and renovators from Barrhaven to Orléans." ]
      ],
      faq: [
        [ "Can purchases wait for a manager's approval?",
          "Yes. Purchase orders and stock changes can wait for an approver, above a limit if you like, and every change is recorded with who did it, when and why." ],
        [ "Can we check equipment out to staff and see who has it?",
          "Yes. Check an item out to a person with a due date. Overdue items are easy to see, and serial-numbered equipment is tracked one by one." ],
        [ "Can someone help us in Ottawa?",
          HELP_BY_EMAIL ]
      ]
    )
  ].freeze

  def self.city(slug) = CITIES.find { |c| c.slug == slug.to_s }

  # A city page's questions: its own, then where the data is kept (as the Privacy Policy says, when it says), the price
  # and the app.
  def self.city_faq(city)
    stored = [ "Where is our data stored?", "In #{Legal.data_location}. You can also export everything whenever you like: every record, photo and file." ] if Legal.data_location
    [ *city.faq, stored, *faq.select { |question, _| question.in?([ "How much does it cost?", "Is there an app to download?" ]) } ].compact
  end

  def self.find(slug) = INDUSTRIES.find { |industry| industry.slug == slug.to_s }

  # A page for a job people search for before they know any product's name (ADR-092): "inventory count app", rather
  # than a kind of business or a city. Every sentence is one the features list (FEATURE_GROUPS) or the help says.
  Topic = Data.define(:slug, :eyebrow, :icon, :search_title, :search_description, :headline, :lede, :sections, :faq)
  COUNT_APP = Topic.new(
    slug: "inventory-count-app", eyebrow: "Inventory count app", icon: "clipboard-check",
    search_title: "Inventory count app: count stock on any phone, even offline",
    search_description: "Count stock together on phones or a hand scanner, scan barcodes with the camera, keep counting with no signal, and review every difference before stock changes.",
    headline: "Count stock on the phones you already have.",
    lede: "A counter that clicks, with a barcode scanner built in. Several people count at once, it keeps counting without signal, and stock only changes once you've reviewed what's different.",
    sections: [
      Section.new("A counter that clicks, with a scanner built in",
                  "One item at a time on a hand tally clicker: +1 for each one you see, −1, ten at a time, or type the number. The camera is built into the counter: one press reads one barcode and counts it, and +1 counts the rest. In the iPhone app the volume buttons pull the trigger.",
                  [ "+1, −1, ten at a time, or type it", "Or a hand scanner that types what it scans", "Count in packs: 3 cases of 12 is 36" ],
                  shot("count-scan-phone", "Counting on a phone with the scanner open: a part's barcode under the red line in the counter's camera window, the scan counted and saved, and +1 and SCAN under it.", phone: true)),
      Section.new("Count together, even with no signal",
                  "Several people count at once, each person's counts kept and progress live for everyone. Every tap and scan is saved at once, and the last scan shows its saved tick with Undo beside it. Without signal, counts save on the device and send when the connection is back.",
                  [ "Several people at once", "Every tap and scan saved", "Keeps counting with no signal" ],
                  shot("count-phone", "Counting one item at a time on a phone: Axle shaft, item 1 of 216 with 108 to go, the count on rolling digits, +1, −1, ±10, SCAN, None here, Skip for now, and Saved.", phone: true)),
      Section.new("Count what you choose, as often as you like",
                  "Everything, a place, a category or chosen items, with no limit on lines. Schedules count a little daily, weekly or monthly, least recently counted first. Blind counts keep the expected number from counters, so they count what's there, and stock received or moved during a count is accounted for.",
                  [ "Full counts, spot checks and cycle counts", "Blind counts", "Work doesn't stop while you count" ],
                  shot("counts", "The Counts page: a spot check in progress, 108 of 216 counted, then how counting is going: the last count 97.3 percent accurate and how recently everything was counted.")),
      Section.new("Review before stock changes",
                  "Every difference is decided first, with recounts when something's off. Each count records how accurate it was, with a month-by-month trend for each site, and what a count found short can become purchase orders.",
                  [ "Differences decided first", "Recounts", "Accuracy by site, month by month" ],
                  shot("accuracy", "The accuracy trend report: overall accuracy 95.9 percent, month by month for the stores.")),
      Section.new("Your first count builds your list",
                  "Start before your item list exists: barcodes it doesn't know keep their counts until you name them. Or bring your spreadsheet first, and check the totals before anything is added. A count can also be downloaded as CSV or printed as a count sheet to write on.",
                  [ "Unknown barcodes kept to name", "Spreadsheet import", "Printable count sheets and CSV" ],
                  shot("small-import", "A spreadsheet import preview: three new items, no problems, and 384 to add, worth $389.40."))
    ],
    faq: [
      [ "What is an inventory count app?",
        "An app for counting the stock you have and comparing it with your records. In #{Brand.name} you count on a phone, tablet or computer: scan a barcode or find the item, count it, and every difference from what was expected waits for review before stock changes." ],
      [ "Can several people count at the same time?",
        "Yes. Several people count the same count at once, each person's counts are kept, and everyone sees the progress live." ],
      [ "Does counting work without internet?",
        "Yes. Counts are saved on the device as you go and sent when the connection is back." ],
      [ "Can I use a barcode scanner?",
        "You don't need one: the phone's camera is built into the counter, and one press of SCAN reads one barcode. #{Brand.name} also takes scans from a hand scanner that types what it scans, like a keyboard; a generic Bluetooth scanner has been checked in the browser and in the iPhone app." ],
      [ "Can counters see the expected quantity?",
        "Only if you want them to. In a blind count, counters don't see what's expected, so they count what's really there; whoever reviews the count sees the differences." ]
    ]
  )

  def self.count_app_faq = [ *COUNT_APP.faq, *faq.select { |question, _| question.in?([ "How much does it cost?", "Is there an app to download?" ]) } ]

  # The open source page's questions: what the licence allows, running your own copy, and what it's for. Every answer
  # is from the page, the licence or the help (Help › Devices for the store apps).
  def self.open_source_faq
    [
      [ "Is #{Brand.name} really open source?",
        "Yes. All of its code is on GitHub under the GNU Affero General Public License, version 3: the same code this site runs, with every feature." ],
      [ "Can we use it in our business?",
        "Yes, for anything, and you can change it however you like. If you share a changed version, or let other people use one over the internet, offer them its complete source code under the same licence." ],
      [ "How do we install it on our own server?",
        "Run the install script from the repository on any computer or server with Docker and 2 GB of memory. It sets up the app, its database and nightly backups, with HTTPS on your own domain. You look after the server, its backups and updates." ],
      [ "Does our own copy have every feature?",
        "Yes, it's the same code. The iPhone and Android apps from the stores sign in to the hosted service only, so on your own server people use #{Brand.name} in a browser, where they can add it to their home screen." ],
      [ "What kind of inventory is it for?",
        "Stock a business keeps, uses or sells, in one place or many: stores, stockrooms, vans, kitchens and job sites. Teams count together on phones, even with no signal, move stock between sites, order and receive, and check tools out. It isn't an accounting system." ],
      *faq.select { |question, _| question == "How much does it cost?" }
    ]
  end

  # Canada's page (ADR-092): made here, data kept here, and the city pages, for "Canadian inventory software".
  def self.canada_faq
    [
      [ "Is #{Brand.name} Canadian?", "Yes. #{Brand.name} is made by Bunker41 Inc. in Sault Ste. Marie, Ontario." ],
      ([ "Where is our data stored?", "In #{Legal.data_location}. You can also export everything whenever you like: every record, photo and file." ] if Legal.data_location),
      [ "Can someone help us set up in person?",
        "In Sault Ste. Marie, yes: email #{Brand.support_email} and we'll arrange a time to come to you. Everywhere else in Canada, help is by email from Bunker41." ],
      [ "Are costs in Canadian dollars?", "Yes. Costs and values are in Canadian dollars, picked from your device's time zone." ],
      *faq.select { |question, _| question.in?([ "How much does it cost?", "Is there an app to download?", "What if there's no signal in the stockroom?" ]) }
    ].compact
  end

  # The iPhone and iPad app's App Store listing (ADR-055) and the Android app's Google Play listing: the store badges
  # (home/_store_badges, ADR-093), search engines' structured data and llms.txt.
  APP_STORE_URL = "https://apps.apple.com/app/id6742420624".freeze
  PLAY_STORE_URL = "https://play.google.com/store/apps/details?id=ca.bunker41.magpie".freeze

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
      ShareCard.new("sponsors", "Founding sponsors", "Help make professional inventory technology accessible to everyone.",
                    "Sponsor #{Brand.name}, open source inventory software.", nil, "handshake"),
      *INDUSTRIES.map { |i| ShareCard.new("for-#{i.slug}", "For #{i.name.downcase}", i.headline, nil, shots.fetch(i.sections.first.shot.name), nil) },
      *COMPETITORS.map { |c| ShareCard.new(c.slug, "Compared with #{c.name}", c.headline, nil, shots.fetch(c.name == "Sortly" ? "checkouts" : "purchase-orders"), nil) },
      *CITIES.map { |c| ShareCard.new("in-#{c.slug}", "#{c.name}, Ontario", c.headline, nil, c.phone, nil) },
      ShareCard.new("in-canada", "Made in Canada", "Inventory software made in Canada.", "Made in Sault Ste. Marie, Ontario.", dashboard, nil),
      ShareCard.new(COUNT_APP.slug, COUNT_APP.eyebrow, COUNT_APP.headline, "Together, with a scanner built in, even with no signal.", count, nil),
      ShareCard.new("learn", "Learn", "Inventory, done well.", "Plain guides to counting, reordering and looking after stock.", nil, "list"),
      *LearnArticle.all.map { |a| ShareCard.new("learn-#{a.slug}", "Inventory guide", a.title, a.summary, nil, a.icon) },
      ShareCard.new("help", "Help", "Step-by-step guides to every part of #{Brand.name}.", nil, nil, "help"),
      *HelpArticle::CHAPTERS.map { |c| ShareCard.new("help-#{c.key}", "Help", c.title, c.blurb, nil, c.icon) },
      ShareCard.new("releases", "What's new", "Every version of #{Brand.name}, newest first.", nil, nil, "sparkles"),
      ShareCard.new("legal", "Terms and privacy", "How #{Brand.name} works with you and your data.", nil, nil, "shield")
    ]
  end

  def self.share_card(key) = share_cards.find { |card| card.key == key.to_s }
end
