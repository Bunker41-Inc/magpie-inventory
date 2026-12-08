module Reports
  # What was used, per item, place and job reference (ADR-064), over a period
  # (default the last 30 days): stock removed as "Used or sold", and stock
  # picked on pick lists before they were removed (ADR-071), which history
  # keeps. Moves, check-outs, damage and losses aren't usage. The job reference
  # filter matches part of a reference. The Inactive view (InactiveStock) is
  # the stock on hand that didn't move, or wasn't used, in a number of days,
  # most valuable first. Grouped in SQL; rows are built for one page (or one
  # export) at a time.
  class Usage < Base
    USAGE_REASONS = %w[usage pick].freeze
    DEFAULT_DAYS = 30

    report title: "Stock usage and inactive inventory", description: "What was used where over a period, and stock on hand that hasn't moved in a while.",
           filters: %i[date_from date_to location_id category_id vendor_id tag_id job_reference], group: "Activity"
    views "used" => [ "Used", "Usage" ], "inactive" => [ "Inactive", "InactiveStock" ]

    def columns
      [ Column.new(key: :item, label: "Item"), Column.new(key: :sku, label: "SKU", type: :code), Column.new(key: :location, label: "Location"),
        (Column.new(key: :job_reference, label: "Job reference") unless unused?), Column.new(key: :uses, label: "Times used", type: :integer), Column.new(key: :used, label: "Used", type: :quantity),
        Column.new(key: :last_used, label: "Last used", type: :datetime), Column.new(key: :on_hand, label: "On hand", type: :quantity),
        Column.new(key: :value, label: "Value on hand", type: :money, cost: true) ].compact
    end

    def unused? = false # the Inactive view's

    def period_note
      return if date_range
      "No dates picked: showing the last #{DEFAULT_DAYS} days (#{period.begin.to_date.strftime('%b %-d')} – #{period.end.to_date.strftime('%b %-d')})."
    end

    def period
      @period ||= begin
        range = date_range
        range ? range : (DEFAULT_DAYS.days.ago.beginning_of_day..Time.current)
      end
    end

    def rows(limit: nil) = build_rows(limit ? query.limit(limit).to_a : query.to_a)
    def each_row(**, &) = build_rows(query.to_a).each(&)
    def count = query.unscope(:order, :select).count.size

    def summary
      return nil unless unused? && show_cost?
      value = StockLevel.from(query.unscope(:order), :stock_levels).sum("stock_levels.on_hand * COALESCE(stock_levels.cost, 0)")
      { "Value of stock not used" => [ value, :money ] }
    end

    # One row per item and location.
    def query
      unused? ? unused_query : used_query
    end

    private

    def used_query
      scope = StockMovement.where(organization:, reason: USAGE_REASONS, location_id: location_scope_ids, created_at: period).joins(:item, :stock_transaction)
      if filters[:job_reference]
        scope = scope.where("stock_transactions.job_reference ILIKE ?", "%#{StockTransaction.sanitize_sql_like(filters[:job_reference].to_s.squish)}%")
      end
      filter_items(scope).group("stock_movements.item_id", "stock_movements.location_id", "stock_transactions.job_reference")
                         .select("stock_movements.item_id, stock_movements.location_id, stock_transactions.job_reference, COUNT(*) AS uses, " \
                                 "SUM(-stock_movements.quantity_delta) AS used, MAX(stock_movements.created_at) AS last_used")
                         .order(Arel.sql("SUM(-stock_movements.quantity_delta) DESC"), "stock_movements.item_id", "stock_movements.location_id",
                                "stock_transactions.job_reference")
    end

    # Stock on hand with no usage movement at that item and place in the period.
    def unused_query
      levels, moves = StockLevel.arel_table, StockMovement.arel_table
      used_here = StockMovement.where(activity).where(created_at: period)
                               .where(moves[:organization_id].eq(levels[:organization_id]))
                               .where(moves[:item_id].eq(levels[:item_id])).where(moves[:location_id].eq(levels[:location_id]))
      scope = StockLevel.where(organization:, location_id: location_scope_ids).joins(:item, :location)
                        .where("items.archived_at IS NULL AND locations.archived_at IS NULL").where(used_here.arel.exists.not)
      filter_items(scope).group("stock_levels.item_id", "stock_levels.location_id").having("SUM(stock_levels.quantity) <> 0")
                         .select("stock_levels.item_id, stock_levels.location_id, SUM(stock_levels.quantity) AS on_hand, MAX(items.cost) AS cost")
                         .order(Arel.sql("SUM(stock_levels.quantity) * MAX(COALESCE(items.cost, 0)) DESC"), "stock_levels.item_id", "stock_levels.location_id")
    end

    def build_rows(records)
      return [] if records.empty?
      pairs = records.map { |r| [ r.item_id, r.location_id ] }
      items = organization.items.where(id: pairs.map(&:first)).index_by(&:id)
      locations = organization.locations.where(id: pairs.map(&:last)).index_by(&:id)
      on_hand = unused? ? records.to_h { |r| [ [ r.item_id, r.location_id ], r.on_hand.to_d ] } : on_hand_for(pairs)
      last_used = last_used_for(pairs) if unused?
      records.map do |r|
        item, key = items[r.item_id], [ r.item_id, r.location_id ]
        quantity = on_hand[key] || 0
        { item: item.name, sku: item.sku, location: locations[r.location_id].path_name, job_reference: (r.job_reference unless unused?),
          uses: unused? ? 0 : r.uses.to_i, used: unused? ? 0 : r.used.to_d, last_used: unused? ? last_used[key] : r.last_used,
          on_hand: quantity, value: item.cost && quantity * item.cost, unit: item.unit_label, links: { item: } }
      end
    end

    # What counts as using stock (the Inactive view can count any movement but a fix to the record).
    def activity = { reason: USAGE_REASONS }

    def on_hand_for(pairs)
      StockLevel.where(organization:, item_id: pairs.map(&:first).uniq, location_id: pairs.map(&:last).uniq)
                .group(:item_id, :location_id).sum(:quantity)
    end

    # Last usage ever (up to the end of the period), for stock that wasn't used in it.
    def last_used_for(pairs)
      scope = StockMovement.where(organization:, item_id: pairs.map(&:first).uniq, location_id: pairs.map(&:last).uniq).where(activity)
      scope = scope.where(created_at: ..period.end) if period.end
      scope.group(:item_id, :location_id).maximum(:created_at)
    end
  end
end
