# Example businesses for trying the crew screens and industry presets
# (ADR-033, ADR-034), each with an owner and a frontline staff login. Loaded
# by db/seeds.rb in development only. Safe to run again: a login that
# already belongs to an organization is left as it is.
module IndustryExamples
  EXAMPLES = [
    { key: "cafe", name: "Corner Café", use_case: "cafe", staff: [ "cafe.crew@example.com", "Sam Crew" ] },
    { key: "plumbing", name: "Northside Plumbing", use_case: "trades", staff: [ "plumbing.tech@example.com", "Tess Tech" ] },
    { key: "salon", name: "Bloom Salon & Spa", use_case: "salon_spa", staff: [ "salon.stylist@example.com", "Remy Stylist" ] },
    { key: "clothing", name: "Thread & Co", use_case: "apparel", staff: [ "clothing.staff@example.com", "Jo Staff" ] },
    { key: "warehouse", name: "Harbour Supply Co.", use_case: "warehouse", staff: [ "warehouse.staff@example.com", "Dev Floor" ] },
    { key: "construction", name: "Ridgeline Builders", use_case: "construction", staff: [ "construction.crew@example.com", "Kai Crew" ] },
    { key: "auto", name: "Eastside Auto & Body", use_case: "auto_repair", staff: [ "auto.tech@example.com", "Ray Tech" ] },
    { key: "retail", name: "Maple & Main Gifts", use_case: "retail", staff: [ "retail.staff@example.com", "Lee Staff" ] },
    { key: "office", name: "Summit Office", use_case: "office_supplies", staff: [ "office.staff@example.com", "Pat Office" ] },
    { key: "small", name: "Juniper Candle Co.", use_case: "small_business", staff: [ "small.staff@example.com", "Ash Maker" ] }
  ].freeze

  module_function

  def call(password:)
    EXAMPLES.each do |example|
      owner = user("#{example[:key]}.owner@example.com", "#{example[:name]} Owner", password)
      next if owner.memberships.exists?
      org = Organizations::Setup.call(user: owner, name: example[:name], use_case: example[:use_case], starter: true)
      staff = user(*example[:staff], password)
      org.memberships.create!(user: staff, role: org.role_for(:crew)) unless staff.memberships.exists?(organization: org)
      send(:"fill_#{example[:key]}", org, org.memberships.find_by!(user: owner))
      puts "Created #{org.name} (/o/#{org.slug}/)"
    end
  end

  def user(email, name, password)
    found = User.find_or_initialize_by(email:)
    return found if found.persisted?
    found.assign_attributes(name:, password:, password_confirmation: password)
    found.skip_confirmation!
    found.save!
    found
  end

  # A till's items-sold export imported as sales (ADR-034, ADR-068): checked, and not yet taken off stock.
  def sales_preview(org, actor, place, filename, csv)
    file = ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new([ "sales", ".csv" ]).tap { |t| t.write(csv); t.rewind },
                                                  filename:, type: "text/csv")
    import = Imports::Ingest.call(organization: org, user: actor.user, file:, kind: "sales")
    import.update!(options: import.options.merge("default_location_id" => place.id))
    Imports::Validate.call(import)
  end

  def stock(org, actor, lines)
    Inventory::Ledger.post!(organization: org, actor:, kind: "adjustment", idempotency_key: SecureRandom.uuid,
                            lines: lines.map { |item, place, qty, lot| Inventory::Ledger::Line.new(item:, location: place, quantity: qty, reason: "initial", lot:) })
  end

  def fill_cafe(org, actor)
    fridge, back, counter = %w[Fridge Back\ room Front\ counter].map { |n| org.locations.find_by!(name: n) }
    oat = org.items.create!(name: "Oat milk", track_lots: true, cost: 4.25)
    soon = oat.lots.create!(organization: org, number: "B13", expires_on: Date.tomorrow)
    later = oat.lots.create!(organization: org, number: "B14", expires_on: 12.days.from_now.to_date)
    whole = org.items.create!(name: "Whole milk", cost: 3.10)
    cups = org.items.create!(name: "12 oz hot cups", cost: 0.08)
    croissant = org.items.create!(name: "Butter croissant", cost: 1.20)
    stock(org, actor, [ [ oat, fridge, 6, soon ], [ oat, fridge, 12, later ], [ whole, fridge, 14, nil ], [ cups, back, 600, nil ], [ croissant, counter, 18, nil ] ])
  end

  def fill_plumbing(org, actor)
    shop, van = org.main_location, org.locations.find_by!(name: "Van 1") # the shop is named after the business (ADR-072)
    elbow = org.items.create!(name: "1/2 in copper elbow", cost: 1.85, part_numbers: %w[CE-12 77620])
    tape = org.items.create!(name: "PTFE thread tape", cost: 0.90)
    valve = org.items.create!(name: "1/2 in ball valve", cost: 12.40)
    stock(org, actor, [ [ elbow, shop, 120, nil ], [ elbow, van, 4, nil ], [ tape, shop, 40, nil ], [ valve, van, 1, nil ] ])
    { elbow => 20, tape => 6, valve => 3 }.each { |item, min| org.reorder_levels.create!(item:, location: van, min_quantity: min) }
    # Two elbows that went on a job, with its work order number (ADR-064).
    Inventory::Ledger.post!(organization: org, actor:, kind: "adjustment", idempotency_key: SecureRandom.uuid, job_reference: "WO-1042 Smith bathroom",
                            lines: [ Inventory::Ledger::Line.new(item: elbow, location: van, quantity: -2, reason: "usage") ])
    org.kits.create!(name: "Water heater install", lines_attributes: [ { item_id: valve.id, quantity: 2 }, { item_id: tape.id, quantity: 1 }, { item_id: elbow.id, quantity: 4 } ])
  end

  def fill_salon(org, actor)
    bar = org.locations.find_by!(name: "Back bar")
    ml = org.units.find_or_create_by!(name: "Millilitre") { |u| u.abbreviation = "ml"; u.decimal_places = 0 }
    colour = org.items.create!(name: "Permanent colour 6N", unit: ml, cost: 0.12)
    developer = org.items.create!(name: "Developer 20 vol", unit: ml, cost: 0.02)
    foils = org.items.create!(name: "Foil sheets", cost: 0.05)
    stock(org, actor, [ [ colour, bar, 900, nil ], [ developer, bar, 3000, nil ], [ foils, bar, 400, nil ] ])
    org.kits.create!(name: "Full colour", lines_attributes: [ { item_id: colour.id, quantity: 60 }, { item_id: developer.id, quantity: 90 } ])
    org.kits.create!(name: "Highlights", lines_attributes: [ { item_id: colour.id, quantity: 40 }, { item_id: developer.id, quantity: 60 }, { item_id: foils.id, quantity: 30 } ])
    shelf = org.locations.find_by!(name: "Retail shelf")
    shampoo = org.items.create!(name: "Repair shampoo 300 ml", sku: "RS-300", cost: 9.50, price: 24)
    mask = org.items.create!(name: "Hydrating mask 200 ml", sku: "HM-200", cost: 12, price: 32)
    stock(org, actor, [ [ shampoo, shelf, 14, nil ], [ mask, shelf, 9, nil ] ])
    sales_preview(org, actor, shelf, "square-items-sold.csv", "Item,SKU,Items Sold\nRepair shampoo 300 ml,RS-300,3\nHydrating mask 200 ml,HM-200,2\nGift card,,1\n")
  end

  def fill_clothing(org, actor)
    stockroom = org.locations.find_by!(name: "Stockroom")
    tees = Items::Variants.new(organization: org, actor:, name: "Classic tee", sku_base: "TEE",
                               options: [ { "name" => "Size", "values" => "S, M, L, XL" }, { "name" => "Colour", "values" => "Black, White, Navy" } ],
                               shared: { "price" => "25", "cost" => "8", "min_quantity" => "2", "category_id" => org.categories.find_by(name: "Tops")&.id })
    tees.save or raise tees.errors.full_messages.to_sentence
    amounts = [ 6, 3, 0, 9, 2, 5 ]
    stock(org, actor, tees.created.each_with_index.filter_map { |item, i| [ item, stockroom, amounts[i % 6], nil ] if amounts[i % 6].positive? })
    sales_preview(org, actor, stockroom, "square-items-sold.csv", "Item,Variation,SKU,Items Sold\nClassic tee,\"M, Black\",,2\n,,TEE-L-NAVY,1\nGift card,,,3\n")
  end

  # Receiving, aisles and shelves; a pallet that came in today waits at receiving to be put away.
  def fill_warehouse(org, actor)
    receiving, shelf_a, shelf_b = [ "Receiving", "Shelf A", "Shelf B" ].map { |n| org.locations.find_by!(name: n) }
    wrap = org.items.create!(name: "Stretch wrap 18 in", sku: "SW-18", cost: 24.00)
    tape = org.items.create!(name: "Packing tape 48 mm", sku: "PT-48", cost: 2.10)
    boxes = org.items.create!(name: "Shipping box 12 x 12 x 12", sku: "BX-121212", cost: 1.35)
    labels = org.items.create!(name: "Thermal labels 4 x 6", sku: "TL-46", cost: 18.50)
    stock(org, actor, [ [ wrap, shelf_a, 12, nil ], [ tape, shelf_a, 144, nil ], [ boxes, shelf_b, 400, nil ], [ labels, shelf_b, 20, nil ] ])
    Inventory::Ledger.post!(organization: org, actor:, kind: "adjustment", idempotency_key: SecureRandom.uuid,
                            lines: [ Inventory::Ledger::Line.new(item: boxes, location: receiving, quantity: 250, reason: "receipt"),
                                     Inventory::Ledger::Line.new(item: wrap, location: receiving, quantity: 24, reason: "receipt") ])
  end

  # The yard, a truck and a job site; tools to check out and fasteners that go into the job.
  def fill_construction(org, actor)
    yard, truck = org.main_location, org.locations.find_by!(name: "Truck 1")
    hammer = org.items.create!(name: "Rotary hammer drill", cost: 389, category: org.categories.find_by(name: "Tools"))
    saw = org.items.create!(name: "Circular saw 7-1/4 in", cost: 179, category: org.categories.find_by(name: "Tools"))
    screws = org.items.create!(name: "Deck screws 3 in, box of 100", cost: 14.90, category: org.categories.find_by(name: "Fasteners"))
    anchors = org.items.create!(name: "Wedge anchors 1/2 in", cost: 1.10, category: org.categories.find_by(name: "Fasteners"))
    stock(org, actor, [ [ hammer, yard, 3, nil ], [ saw, yard, 4, nil ], [ saw, truck, 1, nil ], [ screws, truck, 18, nil ], [ anchors, truck, 60, nil ] ])
  end

  # A parts room for the bays; brake pads and filters go on a repair order.
  def fill_auto(org, actor)
    parts = org.locations.find_by!(name: "Parts room")
    pads = org.items.create!(name: "Front brake pads, ceramic", sku: "BP-4021", cost: 38.00, part_numbers: %w[D1210 PG-1210],
                             category: org.categories.find_by(name: "Brakes"))
    rotor = org.items.create!(name: "Front brake rotor", sku: "BR-5508", cost: 54.00, category: org.categories.find_by(name: "Brakes"))
    filter = org.items.create!(name: "Oil filter PH7317", sku: "OF-7317", cost: 6.20, category: org.categories.find_by(name: "Filters"))
    stock(org, actor, [ [ pads, parts, 8, nil ], [ rotor, parts, 4, nil ], [ filter, parts, 30, nil ] ])
    Inventory::Ledger.post!(organization: org, actor:, kind: "adjustment", idempotency_key: SecureRandom.uuid,
                            lines: [ Inventory::Ledger::Line.new(item: filter, location: parts, quantity: 24, reason: "receipt"),
                                     Inventory::Ledger::Line.new(item: rotor, location: parts, quantity: 2, reason: "receipt") ])
  end

  # A gift shop's floor and back room, and a till export to take off stock.
  def fill_retail(org, actor)
    floor, back = [ "Sales floor", "Back room" ].map { |n| org.locations.find_by!(name: n) }
    mug = org.items.create!(name: "Maple leaf mug", sku: "MUG-ML", cost: 6.50, price: 18)
    candle = org.items.create!(name: "Balsam candle", sku: "CND-BAL", cost: 9.00, price: 26)
    cards = org.items.create!(name: "Lighthouse card set", sku: "CRD-LH", cost: 4.00, price: 12)
    stock(org, actor, [ [ mug, floor, 10, nil ], [ mug, back, 24, nil ], [ candle, floor, 8, nil ], [ cards, floor, 15, nil ] ])
    sales_preview(org, actor, floor, "square-items-sold.csv", "Item,SKU,Items Sold\nMaple leaf mug,MUG-ML,4\nBalsam candle,CND-BAL,2\nGift wrap,,3\n")
  end

  # An office's supply closet, with minimums so the shopping list has something on it.
  def fill_office(org, actor)
    closet = org.locations.find_by!(name: "Supply closet")
    paper = org.items.create!(name: "Copy paper, letter, ream", cost: 7.50, category: org.categories.find_by(name: "Paper"))
    toner = org.items.create!(name: "Toner cartridge 58A", cost: 98.00, category: org.categories.find_by(name: "Printer supplies"))
    coffee = org.items.create!(name: "Coffee pods, box of 24", cost: 16.00, category: org.categories.find_by(name: "Kitchen"))
    pens = org.items.create!(name: "Blue pens, box of 12", cost: 5.25)
    stock(org, actor, [ [ paper, closet, 6, nil ], [ toner, closet, 1, nil ], [ coffee, closet, 2, nil ], [ pens, closet, 9, nil ] ])
    { paper => 10, toner => 2, coffee => 4, pens => 3 }.each { |item, min| org.reorder_levels.create!(item:, location: closet, min_quantity: min) }
  end

  # A small maker's products and supplies, and the spreadsheet they started from, checked and waiting to import.
  def fill_small(org, actor)
    place = org.main_location
    jar = org.items.create!(name: "Amber jar 8 oz", cost: 1.40, category: org.categories.find_by(name: "Supplies"))
    wax = org.items.create!(name: "Soy wax, kg", cost: 6.80, category: org.categories.find_by(name: "Supplies"))
    candle = org.items.create!(name: "Cedar & sage candle", sku: "JC-CS", cost: 7.10, price: 28, category: org.categories.find_by(name: "Products"))
    stock(org, actor, [ [ jar, place, 140, nil ], [ wax, place, 22, nil ], [ candle, place, 36, nil ] ])
    file = ActionDispatch::Http::UploadedFile.new(tempfile: Tempfile.new([ "items", ".csv" ]).tap { |t|
      t.write("Name,SKU,Category,Quantity,Cost,Price\nLavender candle,JC-LV,Products,24,7.10,28\nWooden wicks,,Supplies,300,0.35,\nGift box,JC-GB,Supplies,60,1.90,\n"); t.rewind
    }, filename: "juniper-stock.csv", type: "text/csv")
    Imports::Validate.call(Imports::Ingest.call(organization: org, user: actor.user, file:))
  end
end
