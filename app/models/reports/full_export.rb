module Reports
  # Complete export of an organization's inventory (Excel workbook): items,
  # stock by location, locations, categories and the movement history. Used for
  # backups, migration away, and before closing an account. What the person
  # asking can't see stays out: costs without "see costs", and places outside
  # theirs when they're kept to some.
  class FullExport
    def initialize(organization, membership: nil)
      @org = organization
      @costs = membership.nil? || membership.can?("stock.view_cost")
      @places = membership.visible_locations.select(:id) if membership&.restricted_to_locations?
    end

    def xlsx
      package = Axlsx::Package.new
      wb = package.workbook
      bold = wb.styles.add_style(b: true)
      custom_fields = @org.custom_field_definitions.ordered.to_a

      wb.add_worksheet(name: "Items") do |s|
        s.add_row([ "Item #", "Code", "Name", "SKU", "Barcodes", "Type", "Category", "Tags", "Unit", "Quantity", "Minimum", "Reorder",
                    *("Cost" if @costs), "Price", "Vendor", "Vendor SKU", "Serialized", "Lots", "Archived", "Description", "Notes" ] + custom_fields.map(&:name), style: bold)
        quantities = in_places(@org.stock_levels).group(:item_id).sum(:quantity) if @places
        category_paths = Category.path_names(@org.categories.to_a)
        @org.items.includes(:unit, :vendor, :tags, :item_barcodes).find_each do |i|
          quantity = @places ? quantities.fetch(i.id, 0) : i.quantity_on_hand
          s.add_row([ i.number, i.code, i.name, i.sku, i.barcode_values.join(", "), i.type_label, category_paths[i.category_id], i.tag_names.join(", "),
                      i.unit_label, quantity.to_f, i.min_quantity&.to_f, i.reorder_quantity&.to_f, *([ i.cost&.to_f ] if @costs), i.price&.to_f, i.vendor&.name,
                      i.vendor_sku, i.serialized?, i.track_lots?, i.archived?, i.description, i.notes ] + custom_fields.map { |d| i.custom_field_value(d).to_s }.map { |v| Counts::Report.sanitize(v) })
        end
      end
      wb.add_worksheet(name: "Stock") do |s|
        s.add_row([ "Item #", "Item", "Location", "Lot", "Expires", "Quantity", "Last counted" ], style: bold)
        in_places(@org.stock_levels).where.not(quantity: 0).includes(:item, :location, :lot).find_each do |l|
          s.add_row([ l.item.number, l.item.name, l.location.path_name, l.lot&.number, l.lot&.expires_on&.to_s, l.quantity.to_f, l.last_counted_at&.iso8601 ])
        end
      end
      wb.add_worksheet(name: "Minimums by location") do |s|
        s.add_row([ "Item #", "Item", "Location", "Minimum", "Reorder" ], style: bold)
        in_places(@org.reorder_levels).includes(:item, :location).find_each do |l|
          s.add_row([ l.item.number, l.item.name, l.location.path_name, l.min_quantity.to_f, l.reorder_quantity&.to_f ])
        end
      end
      wb.add_worksheet(name: "Serial numbers") do |s|
        s.add_row([ "Item", "Serial", "Status", "Location", "Condition" ], style: bold)
        in_places(@org.item_units).includes(:item, :location).find_each { |u| s.add_row([ u.item.name, u.serial_number, u.status_label, u.location&.path_name, u.condition ]) }
      end
      wb.add_worksheet(name: "Locations") do |s|
        s.add_row([ "Location", "Type", "Code", "Archived" ], style: bold)
        (@places ? @org.locations.where(id: @places) : @org.locations).find_each { |l| s.add_row([ l.path_name, l.kind_label, l.code, l.archived? ]) }
      end
      wb.add_worksheet(name: "Movements") do |s|
        s.add_row([ "When", "Item", "Location", "Reason", "Change", "After", "By", "Note", "Transaction" ], style: bold)
        in_places(@org.stock_movements).includes(:item, :location, stock_transaction: :user).find_each do |m|
          s.add_row([ m.created_at.iso8601, m.item.name, m.location.path_name, m.reason_label, m.quantity_delta.to_f, m.quantity_after.to_f,
                      m.stock_transaction.user&.name, Counts::Report.sanitize(m.stock_transaction.note.to_s), m.stock_transaction_id ])
        end
      end
      package.to_stream.read
    end

    private

    def in_places(scope) = @places ? scope.where(location_id: @places) : scope
  end
end
