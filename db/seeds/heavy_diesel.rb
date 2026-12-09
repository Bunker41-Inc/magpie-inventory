require "active_support/testing/time_helpers"
require_relative "heavy_diesel_operations"

# A large account, to try Magpie at the size of a big industrial customer: the
# heavy diesel stores of a steelworks, about 30,000 parts for a mobile fleet
# (haul trucks, loaders, slag pot carriers, locomotives), with every module in
# use: serial-numbered tools and rebuilt components, oil and chemicals by lot
# and expiry date, job references, check-outs, purchase orders with approval,
# cycle counts and adjustment approvals. The company, people, vendors and part
# numbers are all made up.
#
#   bin/rails demo:large                  # 30,000 items
#   ITEMS=5000 bin/rails demo:large       # smaller
#   REPLACE=1 bin/rails demo:large        # delete it and build it again
#
# Items are inserted in bulk; creating 30,000 records one at a time takes far
# too long. Starting stock is posted through the ledger as an import, the way a
# customer moving off another system would bring it in, HISTORY_DAYS ago. Then
# each day since is played through the app's own operations (Operations), so
# balances, history and `bin/rails inventory:verify` all agree. The same seed
# builds the same account every time.
class HeavyDieselSeed
  include ActiveSupport::Testing::TimeHelpers
  include Operations

  NAME = "Kestrel Steel"
  PASSWORD = "demo password 123"
  ZONE = "America/Toronto"
  HISTORY_DAYS = 60
  IMPORT_BATCH = 5_000 # the ledger allows 10,000 lines, but its row-lock query fails at about 6,500

  # Fleet the parts are used on, for descriptions (and so search finds them).
  FLEET = [ "100-tonne haul trucks", "wheel loaders", "slag pot carriers", "ladle carriers", "dozers", "motor graders",
            "heavy forklifts", "mobile cranes", "water trucks", "field service trucks", "switcher locomotives", "skid steers" ].freeze

  VENDORS = {
    filtration: [ "Northern Filtration Supply", 3 ], hydraulics: [ "Lakeshore Fluid Power", 2 ],
    bearings: [ "Great North Bearing & Transmission", 4 ], electrical: [ "Ironwood Auto Electric", 3 ],
    fasteners: [ "Keystone Fastener Supply", 2 ], engine: [ "Heavy Iron Diesel Parts", 5 ],
    lubricants: [ "Boreal Lubricants", 2 ], wear: [ "Granite Wear Parts", 10 ], brakes: [ "Ridgeway Truck & Brake", 3 ],
    cab: [ "Northland Cab & Glass", 7 ], tools: [ "Shop Tool Direct", 5 ], supplies: [ "Millwright Industrial Supply", 2 ]
  }.freeze

  # People who sign in. The field tech only sees their own truck.
  PEOPLE = {
    # key => [name, email, role]
    lead: [ "Priya Natarajan", "stores.lead@example.com", "manager" ],
    superintendent: [ "Gord MacLeod", "superintendent@example.com", "admin" ],
    clerk: [ "Ana Ferreira", "stores.clerk@example.com", "member" ],
    marc: [ "Marc Bélanger", "mechanic.marc@example.com", "member" ],
    tom: [ "Tom Kowalski", "mechanic.tom@example.com", "member" ],
    field_tech: [ "Dana Okafor", "field.tech@example.com", "member" ],
    planner: [ "Lee Chen", "planner@example.com", "viewer" ]
  }.freeze

  # The rest of the crew borrow tools from the crib but don't sign in.
  CREW = [ "Raj Patel", "Sylvie Gagnon", "Kevin O'Brien", "Mei Lin Wong", "Darnell Brooks", "Jarek Nowak", "Aisha Mohammed",
           "Luc Tremblay", "Brandon Whitehorse", "Elena Petrova", "Hamid Rahimi", "Josh Kapoor" ].freeze
  CONTRACTORS = [ [ "Northshore Hydraulic Services (contractor)", "Hose and cylinder work in the shop" ],
                  [ "Lakehead Crane Inspection (contractor)", "Annual crane and hoist certification" ] ].freeze

  INCH = %w[1/4 5/16 3/8 7/16 1/2 9/16 5/8 3/4 7/8 1].freeze
  UNC = %w[1/4-20 5/16-18 3/8-16 7/16-14 1/2-13 9/16-12 5/8-11 3/4-10 7/8-9 1-8].freeze
  UNF = %w[1/4-28 5/16-24 3/8-24 7/16-20 1/2-20 9/16-18 5/8-18 3/4-16 7/8-14 1-14].freeze
  BOLT_LENGTHS = %w[1/2 3/4 1 1-1/4 1-1/2 1-3/4 2 2-1/4 2-1/2 2-3/4 3 3-1/2 4 4-1/2 5 6].freeze
  METRIC = { 6 => "1.0", 8 => "1.25", 10 => "1.5", 12 => "1.75", 14 => "2.0", 16 => "2.0", 20 => "2.5", 24 => "3.0" }.freeze
  HOSE = { "-4" => "1/4", "-6" => "3/8", "-8" => "1/2", "-10" => "5/8", "-12" => "3/4", "-16" => "1", "-20" => "1-1/4", "-24" => "1-1/2" }.freeze
  DASH = [ *1..50, *102..178, *201..284, *309..395, *425..475 ].map { |n| format("%03d", n) }.freeze

  # tracking: :serial (one record per unit) or :expiry (lots with expiry dates).
  Family = Struct.new(:category, :weight, :names, :unit, :cost, :stock, :vendor, :kind, :pack, :place,
                      :critical, :line_stock, :tracking, keyword_init: true)

  # Kits the stores staff set up for the services they gather most (ADR-034): parts by name and how many, oil by the
  # litre. When one's used, each line comes from its own shelf or the oil room (Kits::Plan).
  KITS = {
    "PM 250 h service · haul truck" => [
      "Every 250 hours on the 100-tonne haul trucks: engine oil and filter, fuel filters.",
      [ [ "Oil filter, spin-on", 2 ], [ "Fuel filter, primary, 30 micron", 1 ], [ "Fuel filter, secondary, 10 micron", 1 ],
        [ "Fuel water separator, spin-on", 1 ], [ "Engine oil, 15W-40", 38 ] ]
    ],
    "Hydraulic service · wheel loader" => [
      "Every 1,000 hours on the wheel loaders: hydraulic filters, tank breather, and oil to top up.",
      [ [ "Hydraulic filter element, return line, 10 micron", 2 ], [ "Hydraulic filter element, pressure line, 6 micron", 1 ],
        [ "Breather, hydraulic tank, desiccant", 1 ], [ "Hydraulic oil, ISO 46", 20 ] ]
    ]
  }.freeze

  # Tools checked on a schedule: name pattern => days between checks.
  CALIBRATED = { /detector/i => 180, /harness|lifeline|tripod|respirator/i => 180,
                 /torque|multimeter|thermometer|tester|test kit|gauge|borescope|hoist|jack/i => 365 }.freeze

  def initialize(items: 30_000, replace: false, out: $stdout)
    @total, @replace, @out = items, replace, out
    @r = Random.new(4417)
    @part_numbers = Set.new
  end

  def run
    user = User.find_by!(email: "demo@example.com")
    if (existing = user.organizations.find_by(name: NAME))
      unless @replace
        say "#{NAME} already exists (/o/#{existing.slug}/). REPLACE=1 builds it again."
        return existing
      end
      say "Deleting the existing #{NAME}…"
      existing.purge!
    end

    started = Time.current
    install_seed_hooks

    @user = user
    @zone = ActiveSupport::TimeZone[ZONE]
    @opened_at = @zone.now.beginning_of_day - HISTORY_DAYS.days + 6.hours
    at(@opened_at) do
      @org = build_organization
      @owner = user.membership_for(@org)
      build_locations
      build_people
      build_catalog_structure
      insert_items
      import_stock
      build_kits
    end
    play_history
    Inventory::Forecast.refresh!(@org) # how fast each part is used, from the history just played (ADR-078)
    open_alerts

    # The demo login still lands in the small demo; Kestrel Steel is in the organization switcher.
    small = user.organizations.where.not(id: @org.id).order(:id).first
    user.update_column(:last_organization_id, small.id) if small

    say format("Built %s in %ds: %d items, %d locations, %d stock records (/o/%s/)", NAME, Time.current - started,
               @org.items.count, @org.locations.count, @org.stock_levels.count, @org.slug)
    @org
  end

  private

  def say(message) = @out.puts(message)

  # Runs the block with the clock set to `time`. Never nested.
  def at(time, &) = travel_to(time, &)

  # Seed-only changes for this process:
  # * The ledger stamps movements with the database clock; here they follow the
  #   simulated clock, so two months of history read in order.
  # * Low-stock, expiry, overdue and maintenance alerts are opened once at the
  #   end without notifying anyone (`quietly`); otherwise every import batch
  #   would queue a job that emails the owner about hundreds of items.
  #   Approval requests and counts still notify people, as they would.
  def install_seed_hooks
    ActiveSupport::Notifications.unsubscribe("stock_posted.inventory")
    Inventory::Clock.singleton_class.prepend(Module.new { def now = Time.current })
    Alerts::Notifier.singleton_class.prepend(Module.new { def deliver(**) = (super unless Thread.current[:kestrel_quiet]) })
  end

  def quietly
    Thread.current[:kestrel_quiet] = true
    yield
  ensure
    Thread.current[:kestrel_quiet] = false
  end

  # ---- organization, people, places -------------------------------------------

  def build_organization
    # Its places are built below (build_locations), the stores and the shop first.
    org = Organizations::Setup.call(user: @user, name: NAME, use_case: "warehouse", starter: false, currency: "CAD", time_zone: ZONE, main_place: false)
    # Big-ticket orders need a second person's approval; members' adjustments
    # of more than 10 units wait for a manager.
    org.update!(features: %w[purchasing checkouts lots serials],
                po_approval_required: true, po_approval_threshold: 5_000, allow_self_approval: false,
                require_adjustment_approval: true, adjustment_approval_threshold: 10, expiry_warning_days: 60)
    # Two months in, it's long set up: no setup list on Home (Dashboard::SetupSteps).
    org.update!(settings: org.settings.merge("setup_done" => Dashboard::SetupSteps::KEYS))
    org
  end

  def build_people
    @people = PEOPLE.transform_values do |(name, email, role)|
      person = User.find_or_initialize_by(email:)
      if person.new_record?
        person.assign_attributes(name:, password: PASSWORD, password_confirmation: PASSWORD)
        person.skip_confirmation!
        person.save!
      end
      @org.memberships.create!(user: person, role: @org.role_for(role), invited_by: @user)
    end
    @people[:field_tech].membership_locations.create!(organization: @org, location: @trucks[1])
    @crew = CREW.map { |name| @org.people.create!(name:) }
    @contractors = CONTRACTORS.map { |name, notes| @org.people.create!(name:, notes:) }
  end

  def build_locations
    stores = location("Heavy Diesel Stores", "warehouse")
    @receiving = location("Receiving", "area", stores)
    @shelves = (1..20).flat_map do |n|
      aisle = location(format("Aisle %02d", n), "aisle", stores, position: n)
      %w[A B C D E F].each_with_index.map { |letter, i| location("Shelf #{letter}", "shelf", aisle, position: i) }
    end
    @aisles = @shelves.map(&:parent).uniq
    @oil_room = location("Bulk oil room", "room", stores, position: 30)
    @tool_crib = location("Tool crib", "room", stores, position: 31)
    @yard = location("Large parts yard", "area", stores, position: 32)
    @cage = location("Rebuild cage", "room", stores, position: 33)
    @flammables = location("Flammables cabinet", "other", stores, position: 34)

    shop = location("Heavy Diesel Shop", "building")
    @bays = (1..6).map { |n| location("Service bay #{n}", "area", shop, position: n) }
    @trucks = (1..4).map { |n| location("Field service truck #{n}", "vehicle", nil, position: 10 + n) }
    @site = location("No. 7 blast furnace reline site", "job_site", nil, position: 20)
  end

  def location(name, kind, parent = nil, position: 0)
    @org.locations.create!(name:, kind:, parent:, position:)
  end

  def build_catalog_structure
    @vendors = VENDORS.transform_values do |(name, lead_time_days)|
      slug = name.downcase.gsub(/[^a-z]+/, "")
      @org.vendors.create!(name:, lead_time_days:, email: "orders@#{slug}.example", phone: format("705-555-01%02d", @r.rand(100)),
                           account_number: "KS-#{10_000 + @r.rand(90_000)}")
    end
    @units = @org.units.index_by(&:name)
    @oem_field = @org.custom_field_definitions.create!(name: "OEM part number", field_type: "text", position: 0)
    @criticality_field = @org.custom_field_definitions.create!(name: "Criticality", field_type: "dropdown", position: 1,
                                                               options: [ "A: stops a machine", "B: slows work", "C: routine" ])
    @critical_tag = @org.tags.create!(name: "Critical spare")
    @core_tag = @org.tags.create!(name: "Rebuildable core")
    @categories = {}
  end

  def category(path)
    @categories[path] ||= begin
      parent = path.size > 1 ? category(path[0...-1]) : nil
      @org.categories.create!(name: path.last, parent:, position: @categories.size)
    end
  end

  # ---- items -------------------------------------------------------------------

  def insert_items
    families = self.families
    counts = allocate(families)
    now = Time.current
    rows, extras = [], []
    codes = unique_codes(@total)
    number = 0

    families.zip(counts).each do |family, count|
      next if count.zero?
      category_id = category(family.category).id
      names_for(family, count).each do |name, price_point|
        number += 1
        cost = money(family.cost, price_point)
        kind = family.kind || "consumable"
        has_min = kind == "consumable" && @r.rand < 0.7
        min = has_min ? minimum(stock_range(family.stock, cost)) : nil
        critical = family.critical.to_f > @r.rand
        # Rebuilt components are tracked by serial number, for cores and warranty.
        reman = name.include?("remanufactured")
        serial = family.tracking == :serial || reman
        expiry = family.tracking == :expiry
        rows << {
          organization_id: @org.id, number:, code: codes[number - 1], name:, item_type: kind,
          category_id:,
          unit_id: @units.fetch(family.unit || "Each").id, vendor_id: @vendors.fetch(family.vendor).id,
          sku: format("HD%06d", 100_000 + number), vendor_sku: "#{family.vendor.to_s[0, 3].upcase}-#{100_000 + @r.rand(900_000)}",
          cost:, min_quantity: min, reorder_quantity: min && (min * 2),
          description: (@r.rand < 0.45 ? "Used on #{FLEET.sample(@r.rand(1..2), random: @r).join(' and ')}." : nil),
          serialized: serial, track_lots: expiry, track_expiry: expiry,
          custom_fields: custom_fields(critical, kind), created_by_id: @user.id, created_at: now, updated_at: now
        }
        extras << { family:, critical:, reman:, place: reman ? :cage : (family.place || :shelf) }
      end
    end

    rows.each_slice(2_000) { |slice| Item.insert_all!(slice) }
    NumberSequence.upsert({ organization_id: @org.id, key: "item", last_value: number, created_at: now, updated_at: now },
                          unique_by: %i[organization_id key])

    ids = @org.items.order(:number).pluck(:id)
    @catalog = ids.zip(rows, extras).map { |id, row, extra| { id:, row:, **extra } }
    insert_barcodes(now)
    insert_packs(now)
    insert_tags(now)
    say "Inserted #{ids.size} items"
  end

  # Spreads the requested total across families by weight. A list of
  # combinations only has so many; numbered families take the rest.
  def allocate(families)
    total_weight = families.sum(&:weight)
    counts = families.map { |f| [ (f.weight * @total / total_weight.to_f).floor, capacity(f) || Float::INFINITY ].min }
    open = families.each_index.select { |i| capacity(families[i]).nil? }
    open_weight = open.sum { |i| families[i].weight }
    short = @total - counts.sum
    open.each { |i| counts[i] += (short * families[i].weight / open_weight.to_f).floor }
    (@total - counts.sum).times { |n| counts[open[n % open.size]] += 1 }
    counts
  end

  def capacity(family) = family.names.first == :combos ? family.names.last.uniq.size : nil

  def unique_codes(count)
    codes = Set.new
    codes << PublicCode.generate("I") while codes.size < count
    taken = codes.each_slice(5_000).flat_map { |slice| Item.where(code: slice).pluck(:code) }
    taken.each do |code|
      codes.delete(code)
      codes << PublicCode.generate("I") while codes.size < count
    end
    codes.to_a
  end

  # price_point runs 0 (cheapest) to 1; squared, so most parts are cheap.
  def money(range, price_point) = (range.begin + (range.end - range.begin) * (price_point**2)).round(2)
  def minimum(range) = [ (range.begin + (range.end - range.begin) * 0.3 * @r.rand).round, 1 ].max

  # Big-ticket spares are kept in ones and twos.
  def stock_range(range, cost)
    return range if cost.nil? || cost < 250
    top = cost >= 1_000 ? 3 : [ range.end / 2, range.begin + 1 ].max
    range.begin..[ top, range.begin ].max
  end

  def custom_fields(critical, kind)
    return {} if kind == "equipment"
    fields = { @criticality_field.key => critical ? @criticality_field.options[0] : @criticality_field.options[@r.rand < 0.25 ? 1 : 2] }
    fields[@oem_field.key] = format("%07d", @r.rand(10_000_000)) if @r.rand < 0.6
    fields
  end

  # EAN-13 barcodes in the 2xx range GS1 keeps for in-house use, so none can
  # belong to a real product.
  def insert_barcodes(now)
    values = Set.new
    rows = @catalog.select { @r.rand < 0.65 }.map do |entry|
      value = nil
      loop do
        digits = "2#{format('%011d', @r.rand(100_000_000_000))}"
        value = digits + ean_check_digit(digits)
        break if values.add?(value)
      end
      { organization_id: @org.id, item_id: entry[:id], value:, symbology: "ean_13",
        lookup_value: Barcodes::Normalizer.lookup_value(value, symbology: "ean_13"), created_at: now, updated_at: now }
    end
    rows.each_slice(5_000) { |slice| ItemBarcode.insert_all!(slice) }
  end

  def ean_check_digit(digits)
    sum = digits.chars.each_with_index.sum { |d, i| d.to_i * (i.odd? ? 3 : 1) }
    ((10 - sum % 10) % 10).to_s
  end

  # Fasteners and O-rings are counted each but bought by the box or bag; oil is
  # counted in litres and bought by the pail (ADR-026).
  def insert_packs(now)
    rows = @catalog.flat_map do |entry|
      Array(entry[:family].pack).each_with_index.map do |(name, quantity), i|
        { organization_id: @org.id, item_id: entry[:id], name:, quantity:, for_ordering: i.zero?, position: i, created_at: now, updated_at: now }
      end
    end
    rows.each_slice(5_000) { |slice| ItemPack.insert_all!(slice) }
  end

  def insert_tags(now)
    rows = @catalog.flat_map do |entry|
      [ (@critical_tag if entry[:critical]), (@core_tag if entry[:reman]) ].compact.map do |tag|
        { organization_id: @org.id, item_id: entry[:id], tag_id: tag.id, created_at: now, updated_at: now }
      end
    end
    rows.each_slice(5_000) { |slice| ItemTag.insert_all!(slice) }
  end

  # ---- stock -------------------------------------------------------------------

  def import_stock
    items = @org.items.includes(:unit).index_by(&:id)
    @home = {}
    shelved = @catalog.select { |e| e[:place] == :shelf }
    per_shelf = (shelved.size / @shelves.size.to_f).ceil
    shelved.each_with_index { |entry, i| @home[entry[:id]] = @shelves[[ i / [ per_shelf, 1 ].max, @shelves.size - 1 ].min] }
    places = { oil_room: @oil_room, tool_crib: @tool_crib, yard: @yard, cage: @cage, flammables: @flammables }
    @catalog.each { |e| @home[e[:id]] ||= places.fetch(e[:place]) }

    opening = @catalog.to_h { |entry| [ entry[:id], starting_quantity(entry[:family], items.fetch(entry[:id])) ] }.reject { |_, q| q.zero? }
    units = insert_units(opening.select { |id, _| items.fetch(id).serialized? }, items)
    lines = opening.flat_map do |id, quantity|
      item, location = items.fetch(id), @home[id]
      if item.serialized?
        units.fetch(id).map { |unit| Inventory::Ledger::Line.new(item:, location:, quantity: 1, reason: "import", item_unit: unit) }
      elsif item.track_lots?
        opening_lots(item, quantity).map { |lot, part| Inventory::Ledger::Line.new(item:, location:, quantity: part, reason: "import", lot:) }
      else
        [ Inventory::Ledger::Line.new(item:, location:, quantity:, reason: "import") ]
      end
    end
    lines.concat(line_stock(items))

    lines.each_slice(IMPORT_BATCH).with_index(1) do |batch, n|
      Inventory::Ledger.post!(organization: @org, actor: @owner, kind: "import", idempotency_key: "kestrel-import-#{n}", lines: batch,
                              note: "Opening balances from the previous stores system")
      say "Imported stock batch #{n} (#{batch.size} lines)"
    end
  end

  # The kits, each part the first of its name (ignoring the part number) with plenty in stock. A smaller account
  # (ITEMS=…) may not have every part; a kit is made from what there is.
  def build_kits
    KITS.each do |name, (notes, parts)|
      lines = parts.each_with_index.filter_map do |(base, quantity), position|
        item = @org.items.where("name = ? OR name LIKE ?", base, "#{Item.sanitize_sql_like(base)} (%")
                    .where("quantity_on_hand >= ?", quantity * 2).order(:name).first
        { item_id: item.id, quantity:, position: } if item
      end
      @org.kits.create!(name:, notes:, lines_attributes: lines) if lines.size >= 2
    end
  end

  # Serial numbers for the opening stock of serialized items, waiting to be
  # brought into stock by the import (the ledger moves them in).
  def insert_units(quantities, items)
    today = @zone.today
    rows = quantities.flat_map do |id, quantity|
      item = items.fetch(id)
      reman = item.name.include?("remanufactured")
      interval = CALIBRATED.find { |pattern, _| item.name.match?(pattern) }&.last
      serials = Set.new
      Array.new(quantity.to_i) do
        serial = nil
        serial = serial_for(item.name, reman) until serial && serials.add?(serial)
        acquired = today - (reman ? @r.rand(20..300) : @r.rand(60..2_900))
        { organization_id: @org.id, item_id: id, serial_number: serial, status: "retired", location_id: nil,
          condition: reman ? "new" : %w[new good good good fair poor].sample(random: @r), acquired_on: acquired,
          warranty_expires_on: acquired + (reman ? 365 : [ 365, 730, 1_095 ].sample(random: @r)),
          maintenance_interval_days: interval, maintenance_due_on: interval && today + @r.rand(-(interval / 12)..(interval - 30)),
          created_at: Time.current, updated_at: Time.current }
      end
    end
    rows.each_slice(5_000) { |slice| ItemUnit.insert_all!(slice) }
    @org.item_units.order(:id).group_by(&:item_id)
  end

  # "DI2104417" for tools (letters from the name, a year, a number); "RM…" for rebuilt components.
  def serial_for(name, reman)
    return format("RM%08d", @r.rand(100_000_000)) if reman
    format("%s%02d%05d", name.delete("^A-Za-z")[0, 2].upcase, @r.rand(15..25), @r.rand(100_000))
  end

  # One to three lots, the oldest first. A few have expired or expire within
  # the warning window, as on any oil room shelf.
  def opening_lots(item, quantity)
    count = quantity < 3 ? 1 : @r.rand(1..3)
    roll = @r.rand
    expires = @zone.today + (roll < 0.07 ? -@r.rand(5..60) : roll < 0.2 ? @r.rand(5..60) : @r.rand(90..700))
    step = BigDecimal(1) / (10**item.decimal_places)
    parts = Array.new(count - 1) { ((quantity * BigDecimal(@r.rand(0.15..0.35).to_s)) / step).floor * step }
    parts << quantity - parts.sum
    numbers = Set.new
    parts.select(&:positive?).each_with_index.map do |part, i|
      number = nil
      number = format("L%02d%04d", (expires.year - 2) % 100, @r.rand(10_000)) until number && numbers.add?(number)
      lot = item.lots.create!(organization: @org, number:, expires_on: expires + i * @r.rand(60..240))
      [ lot, part ]
    end
  end

  # Most items are stocked; a few are low or out, as in any big storeroom.
  def starting_quantity(family, item)
    min, range = item.min_quantity, stock_range(family.stock, item.cost)
    roll = @r.rand
    whole = if min
      if roll < 0.04 then 0
      elsif roll < 0.09 then @r.rand(1..[ min.to_i, 1 ].max)
      else @r.rand((min.to_i + 1)..[ range.end, min.to_i + 2 ].max)
      end
    else
      roll < 0.06 ? 0 : @r.rand([ range.begin, 1 ].max..range.end)
    end
    item.decimal_places.zero? ? BigDecimal(whole) : BigDecimal(whole) + BigDecimal(@r.rand(10)) / 10
  end

  # Field trucks and service bays keep a little of what's used most. Truck
  # stock has location minimums, so some trucks need topping up from stores.
  def line_stock(items)
    candidates = @catalog.select { |e| e[:family].line_stock && e[:place] == :shelf && e[:row][:item_type] == "consumable" }.map { |e| items.fetch(e[:id]) }
    now = Time.current
    levels = []
    lines = @trucks.flat_map do |truck|
      candidates.sample(120, random: @r).map do |item|
        min = @r.rand(2..4)
        levels << { organization_id: @org.id, item_id: item.id, location_id: truck.id, min_quantity: min, reorder_quantity: min * 2,
                    created_at: now, updated_at: now }
        Inventory::Ledger::Line.new(item:, location: truck, quantity: @r.rand < 0.2 ? @r.rand(1..min) : @r.rand((min + 1)..12), reason: "import")
      end
    end
    lines += @bays.flat_map do |bay|
      candidates.sample(60, random: @r).map { |item| Inventory::Ledger::Line.new(item:, location: bay, quantity: @r.rand(10..50), reason: "import") }
    end
    ReorderLevel.insert_all!(levels)
    lines
  end

  # Open the alerts a real account in this state would have (low and out of
  # stock, lots expiring, tools overdue or due for calibration), without
  # notifying anyone about each one.
  def open_alerts
    ids = @org.items.where.not(min_quantity: nil).pluck(:id) | @org.reorder_levels.pluck(:item_id)
    quietly do
      ids.each_slice(2_000) { |slice| Alerts::Evaluator.check_stock(@org, slice) }
      Alerts::Evaluator.daily(@org)
    end
    # Already there before anyone signed in: no summary goes out about them (Alerts::Summary, ADR-079).
    @org.alerts.open.where(notified_at: nil).update_all(notified_at: Time.current)
    # People have read what's more than a couple of days old.
    @org.notifications.where(created_at: ...2.days.ago).update_all("read_at = created_at + interval '3 hours'")
    say "Opened #{@org.alerts.open.count} alerts"
  end

  # ---- catalog -------------------------------------------------------------------

  # "Base (PREFIX-12345)": storerooms hold many near-identical parts told
  # apart by number. Bases are listed cheapest first, which sets their price.
  def numbered(prefix, bases) = [ :numbered, prefix, bases ]
  # Sized parts, every combination of size, thread, length and so on.
  def combos(prefix, names) = [ :combos, prefix, names ]

  # [name, price point] pairs.
  def names_for(family, count)
    type, prefix, list = family.names
    if type == :numbered
      Array.new(count) do
        index = @r.rand(list.size)
        [ "#{list[index]} (#{part_number(prefix)})", (index + @r.rand) / list.size ]
      end
    else
      list.uniq.shuffle(random: @r).first(count).map { |name| [ name, @r.rand ] }
    end
  end

  # 5/4 → "1-1/4", 2 → "2"
  def inches(value)
    whole, part = value.floor, value - value.floor
    [ (whole if whole.positive?), (part.to_r.to_s if part.positive?) ].compact.join("-")
  end

  def part_number(prefix)
    loop do
      candidate = "#{prefix}-#{@r.rand(10_000..99_999)}"
      return candidate if @part_numbers.add?(candidate)
    end
  end

  def product(*lists, &format) = lists.first.product(*lists.drop(1)).map { |combo| format.call(*combo) }

  def family(category, weight, names, **attrs) = Family.new(category:, weight:, names:, **attrs)

  def families
    [
      # Filters
      family(%w[Filters Oil], 550, numbered("LF", [ "Oil filter, spin-on", "Oil filter, full-flow cartridge", "Oil filter, bypass spin-on", "Oil filter, high-efficiency spin-on" ]),
             cost: 9.0..58.0, stock: 6..40, vendor: :filtration, line_stock: true),
      family(%w[Filters Fuel], 600, numbered("FF", [ "Fuel filter, primary, 30 micron", "Fuel filter, secondary, 10 micron", "Fuel filter, secondary, 4 micron",
                                                     "Fuel water separator, spin-on", "Fuel water separator element", "Fuel filter element, cartridge" ]),
             cost: 12.0..85.0, stock: 6..40, vendor: :filtration, line_stock: true),
      family(%w[Filters Air], 550, numbered("AF", [ "Air filter, primary, radial seal", "Air filter, safety element", "Air filter, primary, axial seal", "Air filter, panel", "Pre-cleaner element" ]),
             cost: 35.0..320.0, stock: 2..16, vendor: :filtration),
      family(%w[Filters Hydraulic], 650, numbered("HF", [ "Hydraulic filter element, return line, 10 micron", "Hydraulic filter element, pressure line, 6 micron",
                                                          "Hydraulic filter, spin-on, 25 micron", "Pilot filter element", "Hydrostatic charge filter", "Case drain filter element", "Suction strainer" ]),
             cost: 25.0..240.0, stock: 2..20, vendor: :filtration),
      family(%w[Filters Other], 650, numbered("XF", [ "Transmission filter element", "Coolant filter, spin-on, with SCA", "Coolant filter, spin-on, blank", "Cab air filter, fresh air",
                                                      "Cab air filter, recirculation", "Breather, hydraulic tank, desiccant", "DEF filter element", "Crankcase ventilation filter" ]),
             cost: 8.0..140.0, stock: 2..24, vendor: :filtration),

      # Engine
      family([ "Engine", "Gaskets & seals" ], 1_100, numbered("EG", [ "Turbo drain gasket", "Thermostat housing gasket", "Water pump gasket", "Turbo inlet gasket",
          "Valve cover gasket", "Exhaust manifold gasket", "Intake manifold gasket", "Front crankshaft seal",
          "Front cover gasket", "Oil pan gasket", "Rear crankshaft seal with wear sleeve", "Cylinder head gasket",
          "Upper engine gasket set", "Lower engine gasket set", "In-frame overhaul gasket kit" ]),
             cost: 3.0..480.0, stock: 1..12, vendor: :engine),
      family([ "Engine", "Fuel system" ], 550, numbered("FI", [ "Injector seal kit", "Fuel line kit", "Fuel priming pump", "Injector harness",
          "Fuel transfer pump", "Fuel injector, remanufactured", "Fuel injector, new", "High-pressure fuel pump, remanufactured" ]),
             cost: 25.0..2_800.0, stock: 0..6, vendor: :engine, critical: 0.15),
      family([ "Engine", "Turbos & air intake" ], 400, numbered("TC", [ "Air intake hose, silicone", "Turbo oil feed line", "Wastegate actuator", "Turbo actuator",
          "Air cleaner housing", "Charge air cooler", "Turbocharger, remanufactured", "Turbocharger, new" ]),
             cost: 18.0..4_200.0, stock: 0..4, vendor: :engine, critical: 0.2),
      family([ "Engine", "Belts" ], 500, combos("BT", product(%w[8PK 10PK 12PK], (1000..2600).step(20).to_a) { |rib, len| "Serpentine belt #{rib}#{len}" } +
                                                      product(%w[AX BX CX 3VX 5VX], (30..120).to_a) { |section, len| "V-belt #{section}#{len}" }),
             cost: 12.0..140.0, stock: 2..12, vendor: :bearings),
      family([ "Engine", "Cooling" ], 400, numbered("CL", [ "Radiator cap, 15 psi", "Thermostat, 82 °C", "Thermostat, 88 °C", "Coolant level sensor",
          "Expansion tank", "Fan blade", "Water pump", "Fan clutch",
          "Oil cooler core", "Radiator core" ]),
             cost: 6.0..3_200.0, stock: 0..10, vendor: :engine),
      family([ "Engine", "Cooling" ], 180, combos("CH", product(%w[1 1-1/4 1-1/2 1-3/4 2 2-1/4 2-1/2 3 3-1/2 4], [ 6, 8, 10, 12, 18, 24, 30, 36, 48 ], %w[EPDM silicone]) { |id, len, mat|
               "Coolant hose, #{id} in ID x #{len} in, #{mat}" }),
             cost: 8.0..90.0, stock: 2..12, vendor: :engine),
      family([ "Engine", "Sensors" ], 700, numbered("SN", [ "Coolant temperature sensor", "Oil pressure sensor", "Camshaft position sensor", "Crankshaft position sensor",
          "Boost pressure sensor", "Fuel pressure sensor", "Transmission output speed sensor", "Exhaust temperature sensor",
          "Hydraulic pressure transducer, 0–5000 psi", "NOx sensor, inlet", "NOx sensor, outlet" ]),
             cost: 45.0..1_100.0, stock: 0..6, vendor: :electrical),

      # Hydraulics
      family([ "Hydraulics", "Hose assemblies" ], 1_500, combos("HA", product(HOSE.to_a, [ "2-wire", "4-spiral", "6-spiral" ], (12..144).step(6).to_a,
                                                                              [ "JIC F x JIC F", "ORFS F x ORFS F", "JIC F x ORFS F", "Code 61 flange x JIC F", "Code 62 flange x ORFS F", "NPTF M x JIC F" ]) { |(dash, inch), spec, len, ends|
               "Hydraulic hose assembly, #{dash} (#{inch} in) #{spec}, #{len} in, #{ends}" }),
             cost: 25.0..380.0, stock: 0..6, vendor: :hydraulics),
      family([ "Hydraulics", "Bulk hose" ], 40, combos("BH", product(HOSE.to_a, [ "2-wire", "4-spiral", "6-spiral", "push-lok" ]) { |(dash, inch), spec| "Hydraulic hose, #{dash} (#{inch} in) #{spec}" } +
                                                             HOSE.map { |dash, inch| "Hose guard, spiral wrap, #{dash} (#{inch} in)" }),
             unit: "Meter", cost: 4.0..48.0, stock: 15..150, vendor: :hydraulics),
      family([ "Hydraulics", "Fittings" ], 1_500, combos("HT", product([ "JIC 37°", "ORFS", "ORB", "NPTF", "BSPP", "metric DIN" ], [ "JIC 37°", "ORFS", "ORB", "NPTF", "BSPP", "metric DIN" ], HOSE.keys.first(7), HOSE.keys.first(7)) { |a, b, sa, sb|
               "Adapter, #{a} male x #{b} female, #{sa} x #{sb}" }),
             cost: 1.5..45.0, stock: 2..40, vendor: :hydraulics, line_stock: true),
      family([ "Hydraulics", "Hose ends & couplers" ], 380, combos("HE", product([ "JIC 37° female swivel", "ORFS female swivel", "NPTF male", "Code 61 flange", "Code 62 flange", "BSPP female swivel", "JIC 37° male" ],
                                                                                 %w[straight 45° 90°], HOSE.keys, %w[2-wire 4-spiral]) { |type, angle, size, hose| "Hose end, crimp, #{type}, #{angle}, #{size}, #{hose}" } +
                                                                         product([ "flat face", "poppet", "screw-to-connect" ], HOSE.keys.first(6), %w[male female]) { |type, size, gender| "Quick coupler, #{type}, #{size}, #{gender}" }),
             cost: 4.0..120.0, stock: 2..24, vendor: :hydraulics),
      family([ "Hydraulics", "Seal kits" ], 230, combos("SK", (50..250).step(10).flat_map { |bore| (25..180).step(5).select { |rod| rod.between?(bore * 0.35, bore * 0.75) }.map { |rod| "Cylinder seal kit, #{bore} mm bore x #{rod} mm rod" } }),
             cost: 18.0..260.0, stock: 0..6, vendor: :hydraulics),
      family([ "Hydraulics", "Seal kits" ], 500, numbered("SK", [ "Swivel joint seal kit", "Pump seal kit", "Motor seal kit", "Valve section seal kit", "Steering cylinder seal kit", "Lift cylinder seal kit", "Tilt cylinder seal kit" ]),
             cost: 18.0..420.0, stock: 0..6, vendor: :hydraulics),
      family([ "Hydraulics", "O-rings" ], 900, combos("OR", product([ "nitrile 70", "nitrile 90", "Viton 75", "HNBR 70" ], DASH) { |compound, dash| "O-ring, #{compound}, -#{dash}" }),
             cost: 0.15..6.0, stock: 10..200, vendor: :hydraulics, pack: [ [ "Bag", 25 ] ], line_stock: true),
      family([ "Hydraulics", "Pumps, motors & valves" ], 450, numbered("HP", [ "Relief valve cartridge", "Solenoid valve, 24 V", "Accumulator, 1 gal", "Pilot control valve",
          "Hydraulic pump, gear", "Steering cylinder", "Main control valve section", "Swing motor",
          "Travel motor, remanufactured", "Hydraulic pump, piston, remanufactured" ]),
             cost: 85.0..14_000.0, stock: 0..2, vendor: :hydraulics, critical: 0.35),

      # Electrical
      family(%w[Electrical Lighting], 48, combos("LT", product(%w[4 5 6 7], %w[round square], %w[flood spot combination], [ "12/24 V", "24 V" ]) { |size, shape, beam, volts|
               "LED work light, #{size} in #{shape}, #{beam} beam, #{volts}" }),
             cost: 38.0..260.0, stock: 1..10, vendor: :electrical),
      family(%w[Electrical Lighting], 400, numbered("LT", [ "Marker lamp, amber, LED", "Dome light, LED", "Turn signal lamp", "Work light bracket",
          "Tail lamp, LED", "Strobe beacon, amber, LED", "Headlamp assembly", "Light bar, LED, 24 in",
          "Light bar, LED, 40 in" ]),
             cost: 6.0..420.0, stock: 1..10, vendor: :electrical),
      family([ "Electrical", "Connectors & terminals" ], 360, combos("EC", product(%w[DT-style DTM-style DTP-style HD-style], [ 2, 3, 4, 6, 8, 12 ], %w[plug receptacle]) { |style, pins, gender| "Sealed connector, #{style}, #{pins}-pin #{gender}" } +
                                                                              product(%w[DT-style DTM-style DTP-style HD-style], [ 2, 3, 4, 6, 8, 12 ], %w[plug receptacle]) { |style, pins, gender| "Wedge lock, #{style}, #{pins}-pin #{gender}" } +
                                                                              product(%w[DT-style DTM-style DTP-style HD-style], %w[20-16 16-14 14-12], %w[pin socket], %w[nickel gold]) { |style, awg, gender, plating| "Terminal, #{style}, #{awg} AWG, #{gender}, #{plating}" } +
                                                                              product(%w[22-18 16-14 12-10 8 6 4 2 1/0 2/0], [ "#6", "#8", "#10", "1/4", "5/16", "3/8", "1/2" ], %w[heat-shrink vinyl bare]) { |awg, stud, type| "Ring terminal, #{type}, #{awg} AWG, #{stud} stud" } +
                                                                              product(%w[3/32 1/8 3/16 1/4 3/8 1/2 3/4 1 1-1/2 2], %w[black red clear]) { |dia, color| "Heat shrink tube, #{dia} in, #{color}, 4 ft" }),
             cost: 0.2..24.0, stock: 10..150, vendor: :electrical, line_stock: true),
      family([ "Electrical", "Wire & cable" ], 82, combos("WR", product(%w[18 16 14 12 10 8], %w[black red white green blue yellow orange brown purple grey pink tan]) { |awg, color| "Wire, GXL, #{awg} AWG, #{color}" } +
                                                                product([ "4 AWG", "2 AWG", "1/0", "2/0", "4/0" ], %w[red black]) { |gauge, color| "Battery cable, #{gauge}, #{color}" }),
             unit: "Meter", cost: 0.4..28.0, stock: 20..300, vendor: :electrical),
      family([ "Electrical", "Fuses, relays & switches" ], 48, combos("FS", { "ATO blade" => [ 5, 7.5, 10, 15, 20, 25, 30 ], "mini blade" => [ 5, 7.5, 10, 15, 20, 25, 30 ], "maxi blade" => [ 30, 40, 50, 60, 80 ],
                                                                              "MIDI" => [ 40, 60, 80, 100, 125, 150 ], "ANL" => [ 100, 150, 200, 250, 300 ], "MEGA" => [ 100, 150, 200, 250, 300, 400 ] }.flat_map { |type, amps| amps.map { |a| "Fuse, #{type}, #{a} A" } } +
                                                                            product([ "12 V", "24 V" ], [ "30 A", "40 A", "70 A" ], %w[4-pin 5-pin]) { |volts, amps, pins| "Relay, #{volts}, #{amps}, #{pins}" }),
             cost: 0.4..32.0, stock: 10..80, vendor: :electrical, line_stock: true),
      family([ "Electrical", "Fuses, relays & switches" ], 300, numbered("SW", [ "Toggle switch, sealed", "Rocker switch", "Pressure switch", "Limit switch",
          "Ignition switch", "Emergency stop switch", "Battery disconnect switch" ]),
             cost: 8.0..180.0, stock: 1..12, vendor: :electrical),
      family([ "Electrical", "Starting & charging" ], 400, numbered("ST", [ "Voltage regulator", "Starter solenoid", "Battery, group 31, 925 CCA", "Battery, 8D, 1,400 CCA",
          "Alternator, remanufactured, 24 V 100 A", "Starter, new, 12 V", "Starter, remanufactured, 24 V", "Alternator, new, 24 V 140 A",
          "Starter, new, 24 V" ]),
             cost: 45.0..1_900.0, stock: 0..6, vendor: :electrical, critical: 0.2),
      family([ "Electrical", "Controls & displays" ], 450, numbered("EC", [ "Horn, 24 V", "Backup alarm, 97 dB", "Wiper motor", "Rear view camera",
          "Joystick controller", "Wiring harness, cab", "Telematics unit", "Display monitor",
          "Wiring harness, engine", "Engine control module, remanufactured" ]),
             cost: 24.0..5_400.0, stock: 0..4, vendor: :electrical, critical: 0.15),

      # Drivetrain
      family(%w[Drivetrain Bearings], 600, combos("BR", product(%w[60 62 63], (0..22).map { |n| format("%02d", n) }, [ "2RS", "ZZ", "open", "2RS C3" ]) { |series, bore, seal| "Ball bearing #{series}#{bore}, #{seal}" } +
                                                        product(%w[302 303 322 323], (4..24).map { |n| format("%02d", n) }) { |series, bore| "Tapered roller bearing #{series}#{bore}" } +
                                                        product(%w[NU NJ NUP], %w[2 3], (4..24).map { |n| format("%02d", n) }) { |type, series, bore| "Cylindrical roller bearing #{type}#{series}#{bore}" } +
                                                        product(%w[222 223], (8..24).map { |n| format("%02d", n) }, [ "", "K" ]) { |series, bore, taper| "Spherical roller bearing #{series}#{bore}#{taper}" } +
                                                        product(%w[3/4 1 1-1/4 1-3/8 1-1/2 1-11/16 1-15/16 2 2-3/16 2-7/16 2-15/16 3-7/16], [ "pillow block", "4-bolt flange" ], [ "set screw", "eccentric collar" ]) { |shaft, housing, lock|
                                                          "Mounted bearing, #{housing}, #{shaft} in shaft, #{lock}" }),
             cost: 6.0..680.0, stock: 1..20, vendor: :bearings),
      family([ "Drivetrain", "Oil seals" ], 900, combos("OS", (20..200).step(5).flat_map { |id| [ 15, 20, 25, 30 ].flat_map { |extra| [ 7, 8, 10, 12 ].map { |width| [ id, id + extra, width ] } } }
                                                          .product([ "single lip", "double lip" ]).map { |(id, od, width), lip| "Oil seal, #{id} x #{od} x #{width} mm, #{lip}" }),
             cost: 2.0..65.0, stock: 2..30, vendor: :bearings, line_stock: true),
      family([ "Drivetrain", "Transmission & axle" ], 800, numbered("TR", [ "Wheel nut", "Wheel stud", "Transmission steel plate", "Transmission friction disc",
          "Transmission solenoid", "Wheel bearing kit", "Differential bearing kit", "Final drive face seal group",
          "Transmission clutch pack", "Axle shaft", "Planetary gear set", "Transmission control valve, remanufactured",
          "Torque converter, remanufactured" ]),
             cost: 4.0..9_800.0, stock: 0..10, vendor: :engine, critical: 0.1),
      family([ "Drivetrain", "Driveline" ], 33, combos("DL", product(%w[1310 1350 1410 1480 1550 1610 1710 1760 1810 SPL170 SPL250], [ "inside snap ring", "outside snap ring", "half round" ]) { |series, style| "Universal joint, #{series} series, #{style}" }),
             cost: 28.0..240.0, stock: 1..8, vendor: :bearings),
      family([ "Drivetrain", "Driveline" ], 280, numbered("DL", [ "Driveshaft center bearing", "Companion flange", "End yoke", "Flange yoke",
          "Slip yoke", "Driveshaft, complete" ]),
             cost: 40.0..2_600.0, stock: 0..4, vendor: :bearings),

      # Brakes & air
      family(%w[Brakes], 650, numbered("BK", [ "Parking brake cable", "Brake pad set", "Wet disc brake friction plate", "Brake shoe kit",
          "Wheel cylinder", "Slack adjuster, automatic", "Treadle valve", "Brake drum",
          "Brake disc", "Brake master cylinder", "Brake accumulator", "Brake cooling pump" ]),
             cost: 12.0..2_400.0, stock: 0..10, vendor: :brakes),
      family([ "Brakes", "Air system" ], 128, combos("AB", product(%w[1/4 3/8 1/2 5/8 3/4], %w[1/8 1/4 3/8 1/2 3/4], [ "straight", "90° elbow", "45° elbow", "tee" ]) { |tube, thread, style|
                                                           "Air fitting, push-to-connect, #{tube} in tube x #{thread} NPT, #{style}" } +
                                                         [ "type 24", "type 30", "type 24/24", "type 30/30", "type 30/30 long stroke", "type 36" ].map { |type| "Brake chamber, #{type}" } +
                                                         product(%w[3/8 1/2], (12..72).step(6).to_a) { |dia, len| "Air brake hose, #{dia} in x #{len} in" }),
             cost: 3.0..260.0, stock: 2..30, vendor: :brakes, line_stock: true),
      family([ "Brakes", "Air system" ], 450, numbered("AB", [ "Gladhand", "Tank drain valve", "Air pressure gauge", "Quick release valve",
          "Air dryer cartridge", "Pressure protection valve", "Relay valve", "Air governor",
          "Air compressor, remanufactured" ]),
             cost: 9.0..1_400.0, stock: 0..8, vendor: :brakes),

      # Ground engaging tools and undercarriage
      family([ "Ground engaging & undercarriage", "Teeth & edges" ], 700, combos("GE", product([ 20, 25, 30, 35, 40, 45, 50, 60, 70, 80 ], [ "general purpose", "long", "heavy duty", "penetration", "abrasion", "twin tip", "flare" ]) { |size, style| "Bucket tooth, size #{size}, #{style}" } +
                                                                                  product([ 20, 25, 30, 35, 40, 45, 50, 60, 70, 80 ], [ "weld-on centre", "weld-on corner", "bolt-on" ]) { |size, style| "Tooth adapter, size #{size}, #{style}" } +
                                                                                  [ 20, 25, 30, 35, 40, 45, 50, 60, 70, 80 ].map { |size| "Tooth pin and retainer, size #{size}" } +
                                                                                  product((24..168).step(6).to_a, [ 6, 8, 10, 12 ], %w[5/8 3/4 1 1-1/4], %w[flat curved double-bevel]) { |len, w, t, profile| "Cutting edge, #{len} x #{w} x #{t} in, #{profile}" } +
                                                                                  product(%w[left right], [ 6, 8, 10, 12 ], %w[5/8 3/4 1 1-1/4]) { |side, w, t| "End bit, #{side}, #{w} x #{t} in" }),
             cost: 14.0..1_800.0, stock: 0..16, vendor: :wear, place: :yard),
      family([ "Ground engaging & undercarriage", "Undercarriage" ], 600, numbered("UC", [ "Track bolt and nut", "Master link", "Track shoe, single grouser", "Track shoe, triple grouser",
          "Sprocket segment", "Carrier roller", "Track roller, single flange", "Track roller, double flange",
          "Front idler", "Recoil spring assembly", "Track link assembly" ]),
             cost: 8.0..6_800.0, stock: 0..20, vendor: :wear, place: :yard),

      # Fasteners
      family(%w[Fasteners Bolts], 2_700, combos("FB", product(%w[5 8], UNC + UNF, BOLT_LENGTHS, [ "yellow zinc", "plain", "zinc" ]) { |grade, thread, len, finish| "Hex bolt, grade #{grade}, #{thread} x #{len} in, #{finish}" } +
                                                      product(%w[8.8 10.9 12.9], METRIC.to_a, [ 16, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100, 120 ]) { |cls, (d, pitch), len| "Hex bolt, class #{cls}, M#{d}x#{pitch} x #{len} mm" } +
                                                      product(UNC + UNF, BOLT_LENGTHS) { |thread, len| "Socket head cap screw, #{thread} x #{len} in, black oxide" } +
                                                      product(UNC, BOLT_LENGTHS) { |thread, len| "Carriage bolt, grade 5, #{thread} x #{len} in" } +
                                                      product(%w[1/2-13 5/8-11 3/4-10 7/8-9 1-8], %w[2 2-1/4 2-1/2 2-3/4 3 3-1/2 4 4-1/2 5 6]) { |thread, len| "Plow bolt, grade 8, #{thread} x #{len} in" }),
             cost: 0.08..6.5, stock: 20..400, vendor: :fasteners, pack: [ [ "Box", 50 ] ], line_stock: true),
      family([ "Fasteners", "Nuts & washers" ], 410, combos("FN", product([ "Hex nut", "Nylon insert lock nut", "Flange nut", "Top lock nut", "Jam nut", "Castle nut" ], [ "grade 5", "grade 8" ], UNC + UNF) { |type, grade, thread| "#{type}, #{grade}, #{thread}" } +
                                                                  product([ "Hex nut", "Nylon insert lock nut", "Flange nut", "Jam nut" ], [ "class 8", "class 10" ], METRIC.to_a) { |type, cls, (d, pitch)| "#{type}, #{cls}, M#{d}x#{pitch}" } +
                                                                  product([ "Flat washer, SAE, hardened", "Flat washer, USS", "Lock washer, split", "Fender washer", "Structural washer, hardened", "Belleville washer" ],
                                                                          INCH.map { |s| "#{s} in" } + METRIC.keys.map { |d| "M#{d}" }) { |type, size| "#{type}, #{size}" }),
             cost: 0.04..2.2, stock: 40..600, vendor: :fasteners, pack: [ [ "Box", 100 ] ], line_stock: true),
      family([ "Fasteners", "Pins, clips & grease fittings" ], 336, combos("FP", product(%w[1/16 3/32 1/8 5/32 3/16 1/4], (2..16).map { |q| q.quo(4) }) { |d, len| "Cotter pin, #{d} x #{inches(len)} in" } +
                                                                                   product(%w[1/4 5/16 3/8 1/2 5/8 3/4 1], %w[1 1-1/2 2 2-1/2 3 4]) { |d, len| "Clevis pin, #{d} x #{len} in" } +
                                                                                   product(%w[1/8 5/32 3/16 1/4 5/16 3/8 1/2], %w[1/2 3/4 1 1-1/4 1-1/2 1-3/4 2 2-1/2 3 4]) { |d, len| "Roll pin, #{d} x #{len} in" } +
                                                                                   product(%w[straight 45° 90°], [ "1/4-28", "1/8 NPT", "1/4 NPT", "M6x1", "M8x1", "M10x1" ]) { |angle, thread| "Grease fitting, #{angle}, #{thread}" } +
                                                                                   product([ 4, 6, 8, 10, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 52, 56, 64, 72, 80, 88, 96, 104 ], %w[zinc stainless]) { |n, metal| "Hose clamp, worm drive, SAE #{n}, #{metal}" } +
                                                                                   product(%w[internal external], (10..80).step(2).to_a) { |type, size| "Retaining ring, #{type}, #{size} mm" }),
             cost: 0.05..4.0, stock: 20..300, vendor: :fasteners, pack: [ [ "Box", 100 ] ], line_stock: true),

      # Fluids and lubricants: counted in litres, bought by the pail or drum.
      family([ "Fluids & lubricants" ], 22, combos("FL", [ "Engine oil, 15W-40", "Engine oil, 10W-30", "Engine oil, 5W-40 synthetic", "Engine oil, 0W-40 synthetic", "Hydraulic oil, ISO 32",
                                                          "Hydraulic oil, ISO 46", "Hydraulic oil, ISO 68", "Hydraulic oil, ISO 46 biodegradable", "Hydraulic oil, ISO 32 low-temperature", "Gear oil, 80W-90",
                                                          "Gear oil, 85W-140", "Gear oil, 75W-90 synthetic", "Transmission fluid, TO-4 SAE 10W", "Transmission fluid, TO-4 SAE 30", "Transmission fluid, TO-4 SAE 50",
                                                          "Final drive oil, SAE 60", "Coolant, extended life, 50/50", "Coolant, extended life, concentrate", "Diesel exhaust fluid", "Compressor oil, ISO 100",
                                                          "Windshield washer fluid, -40", "Slideway oil, ISO 68" ]),
             unit: "Liter", cost: 1.2..9.5, stock: 200..4_000, vendor: :lubricants, pack: [ [ "Pail", 20 ], [ "Drum", 205 ] ], place: :oil_room,
             tracking: :expiry),
      family([ "Fluids & lubricants" ], 8, combos("GR", [ "Grease, EP NLGI 2, lithium complex, 400 g cartridge", "Grease, EP NLGI 1, lithium complex, 400 g cartridge", "Grease, moly 5%, NLGI 2, 400 g cartridge",
                                                         "Grease, high temperature, NLGI 2, 400 g cartridge", "Grease, synthetic arctic, NLGI 1, 400 g cartridge", "Grease, calcium sulfonate, NLGI 2, 400 g cartridge",
                                                         "Grease, open gear, aerosol", "Grease, EP NLGI 2, 55 kg keg" ]),
             cost: 6.0..420.0, stock: 20..300, vendor: :lubricants, pack: [ [ "Case", 30 ] ], place: :oil_room, tracking: :expiry),

      # Cab, body, exhaust, steering
      family([ "Cab & body" ], 1_500, numbered("CB", [ "Mirror glass, convex", "Wiper blade, 22 in", "Grab handle", "Gas strut",
          "Cab door seal", "Door handle", "Wiper arm", "Decal kit, safety",
          "Door latch", "Access ladder step", "Fire extinguisher, 10 lb ABC", "Seat belt, 3 in retractable",
          "AC receiver drier", "Side mirror assembly", "Seat cushion", "HVAC blower motor",
          "Heater core", "Door glass", "Rear window glass", "AC condenser",
          "AC compressor", "Windshield", "Air suspension seat" ]),
             cost: 4.0..2_400.0, stock: 0..8, vendor: :cab),
      family([ "Exhaust & aftertreatment" ], 24, combos("EX", product([ "V-band", "band", "U-bolt", "T-bolt" ], %w[3 3-1/2 4 5 6 7]) { |type, dia| "Exhaust clamp, #{type}, #{dia} in" }),
             cost: 6.0..95.0, stock: 2..20, vendor: :engine),
      family([ "Exhaust & aftertreatment" ], 480, numbered("EX", [ "DPF gasket", "Exhaust flex pipe", "Exhaust stack", "Muffler",
          "DEF injector", "DEF pump", "Diesel oxidation catalyst", "SCR catalyst",
          "Diesel particulate filter, remanufactured" ]),
             cost: 12.0..7_200.0, stock: 0..4, vendor: :engine, critical: 0.1),
      family([ "Steering & suspension" ], 450, numbered("SS", [ "Equalizer bar bushing", "Tie rod end", "Torque rod", "King pin kit",
          "Drag link", "Shock absorber", "Air spring", "Leaf spring",
          "Articulation joint bearing kit", "Steering valve, orbital", "Suspension cylinder, remanufactured" ]),
             cost: 18.0..5_600.0, stock: 0..8, vendor: :engine),

      # Shop supplies
      family([ "Shop supplies", "Abrasives & cutting" ], 234, combos("AC", product(%w[4-1/2 5 6 7 9 14], %w[.045 1/16 3/32 1/8], %w[steel stainless]) { |d, t, use| "Cut-off wheel, #{d} x #{t} in, #{use}" } +
                                                                           product(%w[4-1/2 5 7], [ 40, 60, 80, 120 ], [ "type 27", "type 29" ]) { |d, grit, type| "Flap disc, #{d} in, #{grit} grit, #{type}" } +
                                                                           product((4..64).map { |n| n.quo(64) }, %w[cobalt black-oxide]) { |size, type| "Drill bit, #{type}, #{inches(size)} in" } +
                                                                           product(UNC + UNF, %w[plug bottoming]) { |thread, type| "Tap, #{thread}, #{type}" }),
             cost: 2.0..48.0, stock: 2..40, vendor: :supplies),
      family([ "Shop supplies", "Welding" ], 36, combos("WD", product(%w[E6010 E6011 E7018 E7024], %w[3/32 1/8 5/32 3/16]) { |rod, dia| "Welding rod, #{rod}, #{dia} in, 10 lb" } +
                                                               product(%w[.030 .035 .045 .052], [ "ER70S-6, 33 lb spool", "E71T-1 flux core, 33 lb spool" ]) { |dia, wire| "MIG wire, #{dia} in, #{wire}" } +
                                                               product(%w[.030 .035 .045 .052], [ "contact tip", "nozzle" ]) { |dia, part| "MIG #{part}, #{dia} in" } +
                                                               %w[1/4 5/16 3/8 1/2].map { |d| "Gouging carbon, #{d} in, box of 50" }),
             cost: 1.5..240.0, stock: 2..30, vendor: :supplies),
      family([ "Shop supplies", "PPE & shop consumables" ], 68, combos("PP", product(%w[4 6 8], %w[S M L XL XXL]) { |mil, size| "Nitrile gloves, #{mil} mil, #{size}, box of 100" } +
                                                                             %w[S M L XL XXL].map { |size| "Leather work gloves, #{size}" } +
                                                                             product(%w[A4 A6 A9], %w[S M L XL XXL]) { |level, size| "Cut-resistant gloves, #{level}, #{size}" } +
                                                                             product(%w[clear grey amber], [ "safety glasses", "safety goggles" ]) { |tint, type| "#{type.capitalize}, #{tint}" } +
                                                                             %w[S M L XL 2XL 3XL 4XL].map { |size| "Coveralls, flame resistant, #{size}" } +
                                                                             product([ 4, 8, 11, 14, 21, 36 ], %w[black natural]) { |len, color| "Cable ties, #{len} in, #{color}, 100 pack" } +
                                                                             [ "Ear plugs, box of 200", "Shop towels, 25 lb box", "Absorbent pads, 100 pack", "Absorbent granules, 40 lb", "Brake cleaner, 14 oz aerosol",
                                                                               "Degreaser, 20 L", "Hand cleaner, 4 L", "Spill kit, 95 L" ]),
             cost: 3.0..180.0, stock: 4..60, vendor: :supplies),
      # Sealants, adhesives, brake fluid and paint have a shelf life: kept by lot in the flammables cabinet.
      family([ "Shop supplies", "Chemicals & sealants" ], 40, combos("CS", [ "Thread locker, medium strength (blue), 50 ml", "Thread locker, high strength (red), 50 ml",
                                                                             "Thread locker, wicking (green), 50 ml", "Thread locker, removable (purple), 10 ml", "Retaining compound, 50 ml",
                                                                             "RTV silicone gasket maker, black, 300 ml", "RTV silicone gasket maker, grey, 300 ml", "RTV silicone gasket maker, red high-temp, 300 ml",
                                                                             "Anaerobic gasket maker, 50 ml", "Flange sealant, 300 ml", "Pipe thread sealant with PTFE, 250 ml", "Hydraulic thread sealant, 50 ml",
                                                                             "Anti-seize, copper, 450 g", "Anti-seize, nickel, 450 g", "Anti-seize, food grade, 450 g", "Epoxy putty, steel, 114 g",
                                                                             "Two-part epoxy, 50 ml cartridge", "Structural adhesive, methacrylate, 50 ml", "Instant adhesive, 20 g", "Rubber splice cement, 250 ml",
                                                                             "Brake fluid, DOT 3, 1 L", "Brake fluid, DOT 4, 1 L", "Mineral brake fluid, 1 L", "Penetrating oil, 400 g aerosol",
                                                                             "Contact cleaner, 400 g aerosol", "Silicone spray, 400 g aerosol", "Chain and cable lubricant, 400 g aerosol",
                                                                             "Battery terminal protector, aerosol", "Starting fluid, aerosol", "Leak detection dye, 250 ml",
                                                                             "Marking paint, fluorescent orange, aerosol", "Marking paint, white, aerosol", "Paint, safety yellow, aerosol",
                                                                             "Paint, safety yellow, 3.78 L", "Paint, gloss black, aerosol", "Primer, zinc-rich, aerosol", "Rust converter, 1 L",
                                                                             "Galvanizing compound, aerosol", "Hose assembly lubricant, 1 L", "O-ring lubricant, silicone, 150 g" ]),
             cost: 6.0..95.0, stock: 4..36, vendor: :supplies, place: :flammables, tracking: :expiry),

      # Tools are lent from the crib by serial number.
      family([ "Tools" ], 500, numbered("T", [ "Infrared thermometer", "Digital multimeter", "Seal driver kit", "Gland nut wrench set",
          "Track tension gauge", "Slide hammer puller set", "Cooling system pressure tester", "Torque wrench, 1/2 in drive, 30–250 ft-lb",
          "Bottle jack, 20 ton", "Impact socket set, 3/4 in drive, SAE", "Impact socket set, 3/4 in drive, metric", "Battery and charging tester",
          "Cordless grease gun", "Bearing puller, 10 ton", "Wheel dolly, 1,500 lb", "Lever hoist, 3 ton",
          "Bottle jack, 50 ton", "Torque wrench, 3/4 in drive, 100–600 ft-lb", "Impact wrench, 1/2 in drive, cordless", "Borescope",
          "Hydraulic ram kit, 10 ton", "Hose cut-off saw", "Impact wrench, 1 in drive, pneumatic", "Torque multiplier, 1 in drive",
          "Hydraulic pressure test kit", "Hydraulic cylinder jack, 100 ton", "Heavy-duty diagnostic adapter", "Hose crimper" ]),
             cost: 40.0..6_500.0, stock: 1..3, vendor: :tools, kind: "equipment", place: :tool_crib, tracking: :serial),
      # Gas detectors and fall protection are serial-numbered and checked on a schedule.
      family([ "Tools", "Safety equipment" ], 12, combos("SE", [ "Portable 4-gas detector", "Single-gas detector, H2S", "Single-gas detector, CO", "Fall arrest harness, full body",
                                                                "Self-retracting lifeline, 6 ft", "Confined space tripod and winch", "Arc flash suit, category 4", "Supplied-air respirator",
                                                                "Two-way radio, intrinsically safe", "Lockout station, 20 lock", "Eyewash station, portable", "First aid kit, industrial" ]),
             cost: 120.0..4_800.0, stock: 2..8, vendor: :tools, kind: "equipment", place: :tool_crib, tracking: :serial),
      # Lent by the handful and counted back in.
      family([ "Tools", "Loaner equipment" ], 10, combos("LE", [ "Lockout padlock, keyed different, red", "Lockout hasp, steel", "Wheel chocks, pair", "Traffic cone, 28 in",
                                                                "Jack stands, 12 ton, pair", "Extension cord, 50 ft, 12/3", "LED drop light, rechargeable", "Barricade tape, 1,000 ft",
                                                                "Drip pan, 20 L", "Ratchet strap, 2 in x 27 ft" ]),
             cost: 8.0..180.0, stock: 10..60, vendor: :tools, kind: "equipment", place: :tool_crib)
    ]
  end
end
