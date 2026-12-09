# Example businesses for trying the crew screens and industry presets
# (ADR-033, ADR-034), each with an owner and a frontline staff login. Loaded
# by db/seeds.rb in development only. Safe to run again: a login that
# already belongs to an organization is left as it is.
module IndustryExamples
  EXAMPLES = [
    { key: "cafe", name: "Corner Café", use_case: "cafe", staff: [ "cafe.crew@example.com", "Sam Crew" ] },
    { key: "plumbing", name: "Northside Plumbing", use_case: "trades", staff: [ "plumbing.tech@example.com", "Tess Tech" ] },
    { key: "salon", name: "Bloom Salon & Spa", use_case: "salon_spa", staff: [ "salon.stylist@example.com", "Remy Stylist" ] },
    { key: "clothing", name: "Thread & Co", use_case: "apparel", staff: [ "clothing.staff@example.com", "Jo Staff" ] }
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
end
