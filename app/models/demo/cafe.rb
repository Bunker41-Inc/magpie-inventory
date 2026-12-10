module Demo
  # The shared demo account's business (ADR-046, ADR-086): a café, with a photo on every item so the screens (and the
  # screenshots taken of them) look like a real business. Milk by lot and expiry date, pastries in the freezer and on
  # the counter, cups by the sleeve and the case, an espresso machine and grinders with service dates, and coffee urns
  # lent out for catering. All stock is posted through the ledger like any other inventory, and the photos are
  # attached from db/demo/cafe (public domain or CC0; see CREDITS.md there).
  class Cafe
    NAME = "Daybreak Coffee"
    PHOTOS = Rails.root.join("db/demo/cafe")

    # name, category, unit, cost, price, min, photo, stock by place ({ place => quantity }, or for milk
    # { place => [[lot, days until it expires, quantity], ...] }), and extras: barcode, packs, lots, serials.
    ITEMS = [
      [ "Espresso beans, house blend (1 kg)", "Coffee & tea", "Each", "24.00", nil, 6, "espresso-beans", { "Back room" => 9 }, { barcode: "2000000000015" } ],
      [ "Decaf espresso beans (1 kg)", "Coffee & tea", "Each", "27.50", nil, 2, "decaf-beans", { "Back room" => 3 } ],
      [ "Earl Grey tea (100 bags)", "Coffee & tea", "Each", "11.50", nil, 2, "tea", { "Back room" => 4 } ],
      [ "Whole milk (4 L)", "Milk & dairy", "Each", "6.20", nil, 8, "milk", { "Fridge" => [ [ "W1205", 2, 4 ], [ "W1209", 7, 8 ] ] }, { lots: true } ],
      [ "Oat milk (1 L)", "Milk & dairy", "Each", "3.40", nil, 12, "oat-milk", { "Fridge" => [ [ "B13", 1, 3 ], [ "B14", 20, 6 ] ] }, { lots: true } ],
      [ "Whipping cream (1 L)", "Milk & dairy", "Each", "5.10", nil, 3, "cream", { "Fridge" => [ [ "C0412", 5, 4 ] ] }, { lots: true } ],
      [ "Maple syrup (500 ml)", "Syrups & sauces", "Each", "14.50", nil, 2, "maple-syrup", { "Front counter" => 1, "Back room" => 3 }, { barcode: "012345678905" } ],
      [ "Butter croissant", "Food", "Each", "0.95", "3.75", 24, "croissant", { "Freezer" => 36, "Front counter" => 8 } ],
      [ "Blueberry muffin", "Food", "Each", "1.10", "3.95", 12, "muffin", { "Freezer" => 24, "Front counter" => 6 } ],
      [ "Chocolate chip cookie", "Food", "Each", "0.60", "2.50", 12, "cookie", { "Front counter" => 14 } ],
      [ "Everything bagel", "Food", "Each", "0.70", "3.25", 12, "bagel", { "Front counter" => 4 } ],
      [ "12 oz hot cups", "Cups & lids", "Each", "0.09", nil, 500, "cups", { "Back room" => 1000, "Front counter" => 150 },
        { packs: [ [ "Sleeve", 50, false ], [ "Case", 1000, true ] ] } ],
      [ "Hot cup lids", "Cups & lids", "Each", "0.04", nil, 500, "lids", { "Back room" => 400 }, { packs: [ [ "Case", 1000, true ] ] } ],
      [ "Brown sugar cubes (1 kg)", "Food", "Each", "6.40", nil, 2, "sugar", { "Back room" => 4, "Front counter" => 1 } ],
      [ "Sanitizer spray (1 L)", "Cleaning", "Each", "7.25", nil, 2, "cleaner", { "Back room" => 2 } ],
      # Equipment: one of each by serial number, with service dates (days from today; the machine is due this week).
      [ "Espresso machine, 2-group", "Equipment", "Each", "9800.00", nil, nil, "espresso-machine", { "Front counter" => [ [ "EM-2207-0415", 5, 90 ] ] }, { serials: true } ],
      [ "Coffee grinder", "Equipment", "Each", "1450.00", nil, nil, "grinder",
        { "Front counter" => [ [ "GR-1921-0388", 41, 180 ], [ "GR-1921-0390", 112, 180 ] ] }, { serials: true } ],
      [ "Coffee urn, 10 L", "Equipment", "Each", "240.00", nil, nil, "urn",
        { "Back room" => [ [ "URN-01", nil, nil ], [ "URN-02", nil, nil ], [ "URN-03", nil, nil ] ] }, { serials: true } ]
    ].freeze

    def self.build(user, name: NAME, time_zone: nil) = new(user).build(name:, time_zone:)

    def initialize(user)
      @user = user
    end

    def build(name:, time_zone:)
      organization = Organizations::Setup.call(user: @user, name:, use_case: "cafe", time_zone:)
      populate(organization)
      organization
    end

    def populate(organization)
      @org = organization
      @org.update!(features: @org.features | %w[lots serials checkouts])
      @membership = @user.membership_for(@org)
      @places = @org.locations.index_by(&:name)
      @categories = @org.categories.index_by(&:name)
      @categories["Equipment"] ||= @org.categories.create!(name: "Equipment")
      @units = @org.units.index_by(&:name)

      lines = ITEMS.flat_map { |row| add_item(*row) }
      Inventory::Ledger.post!(organization: @org, actor: @membership, kind: "adjustment", idempotency_key: "demo-cafe-initial",
                              lines:, note: "Starting stock")
      add_waste
      lend_an_urn
      add_counts
    end

    private

    def add_item(name, category, unit, cost, price, min, photo, stock, extras = {})
      item = @org.items.create!(name:, category: @categories.fetch(category), unit: @units.fetch(unit), cost:, price:,
                                min_quantity: min, item_type: extras[:serials] ? "equipment" : "consumable",
                                track_lots: extras[:lots] || false, serialized: extras[:serials] || false, created_by: @user)
      item.item_barcodes.create!(organization: @org, value: extras[:barcode]) if extras[:barcode]
      Array(extras[:packs]).each { |pack, quantity, ordering| item.item_packs.create!(organization: @org, name: pack, quantity:, for_ordering: ordering) }
      attach_photo(item, photo)
      stock.flat_map do |place, quantity|
        location = @places.fetch(place)
        if extras[:lots] then lot_lines(item, location, quantity)
        elsif extras[:serials] then unit_lines(item, location, quantity)
        else [ Inventory::Ledger::Line.new(item:, location:, quantity: quantity.to_s, reason: "initial") ]
        end
      end
    end

    def attach_photo(item, photo)
      path = PHOTOS.join("#{photo}.jpg")
      return unless path.exist?
      item.photos.attach(io: File.open(path), filename: "#{photo}.jpg", content_type: "image/jpeg")
    end

    def lot_lines(item, location, lots)
      lots.map do |number, days, quantity|
        lot = item.lots.create!(organization: @org, number:, expires_on: today + days)
        Inventory::Ledger::Line.new(item:, location:, quantity: quantity.to_s, reason: "initial", lot:)
      end
    end

    def unit_lines(item, location, units)
      units.map do |serial, due_in, interval|
        unit = item.item_units.create!(organization: @org, serial_number: serial, status: "retired", condition: "good",
                                       acquired_on: today - 400, maintenance_interval_days: interval,
                                       maintenance_due_on: due_in && today + due_in)
        Inventory::Ledger::Line.new(item:, location:, quantity: "1", reason: "initial", item_unit: unit)
      end
    end

    # Yesterday's two muffins that went stale: what the waste report and the crew's "Use or waste" show.
    def add_waste
      muffin = @org.items.find_by!(name: "Blueberry muffin")
      Inventory::Ledger.post!(organization: @org, actor: @membership, kind: "adjustment", idempotency_key: "demo-cafe-waste",
                              lines: [ Inventory::Ledger::Line.new(item: muffin, location: @places.fetch("Front counter"), quantity: "-2",
                                                                   reason: "spoiled") ],
                              note: "Stale by closing")
    end

    # One urn out for a catering order, back tomorrow afternoon.
    def lend_an_urn
      urn = @org.items.find_by!(name: "Coffee urn, 10 L")
      person = @org.people.create!(name: "Maya Singh", notes: "Catering orders")
      due = today + 1
      form = Checkouts::CheckOut.new(organization: @org, actor: @membership, item: urn, location: @places.fetch("Back room"),
                                     item_unit: urn.item_units.order(:serial_number).first, person:, condition_out: "good",
                                     due_at: @org.zone.local(due.year, due.month, due.day, 15, 0), notes: "Office breakfast, 40 people",
                                     idempotency_key: "demo-cafe-urn")
      form.save or raise ActiveRecord::RecordInvalid, form
    end

    # A finished count of the food (one croissant short, put right) and a full count under way with a new barcode
    # waiting to be named, so the counting screens have something to show.
    def add_counts
      finished = start_count(name: "Food count", scope_kind: "categories", category_ids: [ @categories.fetch("Food").id ])
      finished.lines.order(:id).each_with_index do |line, i|
        counted = i.zero? ? [ line.expected_quantity - 1, 0 ].max : line.expected_quantity
        Counts::RecordEntry.call(count: finished, actor: @membership, client_uuid: "demo-cafe-finished-#{line.id}", line:,
                                 quantity: counted.to_s("F"), mode: "set")
      end
      Counts::Workflow.submit!(count: finished, actor: @membership)
      Counts::Analysis.for(finished.reload).unresolved.each do |row|
        Counts::Workflow.resolve!(count: finished, actor: @membership, line: row.line, resolution: "adjust", note: "Went out as a staff breakfast")
      end
      Counts::Complete.call(count: finished.reload, actor: @membership)

      back = @places.fetch("Back room")
      current = start_count(name: "Full count", scope_kind: "everything")
      current.lines.joins(:item).where(location: back, items: { serialized: false, track_lots: false }).order(:id).limit(4).each do |line|
        Counts::RecordEntry.call(count: current, actor: @membership, client_uuid: "demo-cafe-current-#{line.id}", line:,
                                 quantity: line.expected_quantity.to_s("F"), mode: "set")
      end
      Counts::RecordEntry.call(count: current, actor: @membership, client_uuid: "demo-cafe-new-code", code: "SAMPLE-0001", quantity: 3,
                               location: back, source: "scan")
    end

    def start_count(**attrs)
      form = Counts::Create.new(organization: @org, actor: @membership, **attrs)
      form.save or raise ActiveRecord::RecordInvalid, form
      form.count
    end

    def today = @org.zone.today
  end
end
