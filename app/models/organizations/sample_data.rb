module Organizations
  # Builds a clearly-labelled demo organization (organizations.demo = true) so
  # people can explore without touching real data. All stock is posted through
  # the ledger like any other inventory.
  class SampleData
    ITEMS = [
      # name, category, unit, cost, price, min, item_type, barcode, stock by location
      [ "Cordless drill 18V", "Power tools", "Each", "129.00", "189.00", 2, "equipment", "0885911612617", { "Shop" => 4, "Truck 1" => 1 } ],
      [ "Impact driver", "Power tools", "Each", "99.00", "149.00", 2, "equipment", nil, { "Shop" => 1 } ],
      [ "Circular saw", "Power tools", "Each", "149.00", nil, 1, "equipment", nil, { "Shop" => 2 } ],
      [ "Claw hammer 16oz", "Hand tools", "Each", "18.50", "29.00", 3, "equipment", "0076174510015", { "Shop" => 6, "Truck 1" => 2 } ],
      [ "Tape measure 25ft", "Hand tools", "Each", "12.00", "19.00", 4, "equipment", nil, { "Shop" => 3, "Truck 1" => 2 } ],
      [ "Safety glasses", "Safety gear", "Each", "4.25", "8.00", 20, "consumable", "0012345678905", { "Shop" => 14 } ],
      [ "Work gloves (L)", "Safety gear", "Each", "2.00", nil, 60, "consumable", nil, { "Shop" => 24 } ],
      [ "Drywall screws #8 1-5/8\"", "Fasteners", "Box", "9.80", "15.00", 10, "consumable", "0038902014210", { "Shop" => 22, "Truck 1" => 4 } ],
      [ "Wood glue 16oz", "Supplies", "Each", "6.40", "11.00", 6, "consumable", nil, { "Shop" => 0 } ],
      [ "PVC pipe 1/2\" (10ft)", "Supplies", "Each", "3.10", "6.50", 30, "consumable", nil, { "Shop" => 48 } ],
      [ "Copper wire 12AWG", "Supplies", "Meter", "1.20", "2.40", 100, "consumable", nil, { "Shop" => "152.5" } ],
      [ "Shop vacuum", "Power tools", "Each", "89.00", nil, nil, "equipment", nil, { "Shop" => 1 } ]
    ].freeze

    # The first place's name (Organizations::Setup's main_place): the items below are stocked there.
    MAIN_PLACE = "Shop"

    def self.create_for(user, time_zone: nil) = new(user, time_zone:).create

    def initialize(user, time_zone: nil)
      @user = user
      @time_zone = time_zone
    end

    def create
      organization = Setup.call(user: @user, name: "Sample workspace", use_case: "tools_equipment", starter: true, time_zone: @time_zone,
                                main_place: MAIN_PLACE)
      organization.update!(demo: true, slug: "sample-#{SecureRandom.alphanumeric(6).downcase}")
      populate(organization)
      organization
    end

    def populate(organization)
      membership = @user.membership_for(organization)
      locations = organization.locations.index_by(&:name)
      locations[MAIN_PLACE] ||= organization.main_location # named after the business (ADR-072)
      categories = organization.categories.index_by(&:name)
      categories["Supplies"] ||= organization.categories.create!(name: "Supplies")
      # One inside another, to show they nest: Supplies › Fasteners.
      categories["Fasteners"] ||= organization.categories.create!(name: "Fasteners", parent: categories["Supplies"])
      units = organization.units.index_by(&:name)
      # Nobody counts loose screws: they're tracked by the box, so the box is their unit.
      units["Box"] ||= organization.units.create!(name: "Box", abbreviation: "box", decimal_places: 0)

      lines = []
      ITEMS.each do |name, category, unit, cost, price, min, type, barcode, stock|
        item = organization.items.create!(
          name:, category: categories[category], unit: units[unit], cost:, price:, min_quantity: min, item_type: type,
          created_by: @user, tag_names: [ "sample" ]
        )
        item.item_barcodes.create!(organization:, value: barcode) if barcode
        # Gloves are counted in pairs and come in packs of 12 (ADR-026).
        item.item_packs.create!(organization:, name: "Pack", quantity: 12, for_ordering: true) if name == ITEMS[6].first
        stock.each do |location_name, qty|
          next if qty.to_s == "0"
          lines << Inventory::Ledger::Line.new(item:, location: locations.fetch(location_name), quantity: qty.to_s, reason: "initial")
        end
      end

      Inventory::Ledger.post!(organization:, actor: membership, kind: "adjustment", idempotency_key: "sample-data-initial",
                              lines:, note: "Sample starting stock")
      # The truck runs low on screws the shop has plenty of: a move before buying (ADR-027).
      organization.reorder_levels.create!(item: organization.items.find_by!(name: ITEMS[7].first), location: locations.fetch("Truck 1"), min_quantity: 6, reorder_quantity: 6)
      add_sample_counts(organization, membership)
    end

    private

    # One finished count (with a difference that was resolved) and one under
    # way with a new barcode waiting to be named, so the counting screens have
    # something to show.
    def add_sample_counts(organization, membership)
      shop = organization.locations.find_by(name: "Shop") || organization.locations.first
      finished = start_count(organization, membership, name: "Shop count", scope_kind: "locations", location_ids: [ shop.id ])
      finished.lines.order(:id).each_with_index do |line, i|
        counted = i == 2 ? [ line.expected_quantity - 1, 0 ].max : line.expected_quantity
        Counts::RecordEntry.call(count: finished, actor: membership, client_uuid: "sample-finished-#{line.id}", line:, quantity: counted.to_s("F"), mode: "set")
      end
      Counts::Workflow.submit!(count: finished, actor: membership)
      Counts::Analysis.for(finished.reload).unresolved.each do |row|
        Counts::Workflow.resolve!(count: finished, actor: membership, line: row.line, resolution: "adjust", note: "One went missing")
      end
      Counts::Complete.call(count: finished.reload, actor: membership)

      current = start_count(organization, membership, name: "Full count", scope_kind: "everything")
      current.lines.where(location: shop).order(:id).limit(4).each do |line|
        Counts::RecordEntry.call(count: current, actor: membership, client_uuid: "sample-current-#{line.id}", line:, quantity: line.expected_quantity.to_s("F"), mode: "set")
      end
      Counts::RecordEntry.call(count: current, actor: membership, client_uuid: "sample-new-code", code: "SAMPLE-0001", quantity: 3, location: shop, source: "scan")
    end

    def start_count(organization, membership, **attrs)
      form = Counts::Create.new(organization:, actor: membership, **attrs)
      form.save or raise ActiveRecord::RecordInvalid, form
      form.count
    end
  end
end
