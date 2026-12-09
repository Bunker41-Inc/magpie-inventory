module Kits
  # Where each line of a kit comes from when it's used (ADR-034). A stores room keeps oil in the oil room and filters on
  # their own shelves, so one "From where?" for the whole kit (which started on the building) left every line short.
  # Each line starts at the place this person last took that item from, if there's enough of it there; else the place
  # with enough of it, most first; else wherever there's most, and it says it's short. Any line's place can be
  # changed, and a lot-tracked line takes one lot, the first to expire that has enough.
  class Plan
    # usable: what one line can take there: all of it, or for a lot-tracked item the biggest lot.
    Option = Data.define(:location, :quantity, :usable)

    Line = Struct.new(:kit_line, :item, :quantity, :location, :options, keyword_init: true) do
      def skipped? = quantity.nil? || quantity <= 0
      def option = options.find { |o| o.location.id == location&.id }
      def here = option&.quantity || BigDecimal(0)
      def usable = option&.usable || BigDecimal(0)
      def short? = !skipped? && usable < quantity
    end

    attr_reader :lines

    # places: { kit line id => location id } chosen on the form; amounts: { kit line id => "2" } typed there.
    # everywhere: one place for every line without its own (the form before each line had one).
    def initialize(kit:, membership:, locations:, places: {}, amounts: {}, everywhere: nil)
      @kit, @membership, @locations = kit, membership, locations
      @places, @amounts = places.to_h.transform_keys(&:to_s), amounts.to_h.transform_keys(&:to_s)
      @everywhere = everywhere
      @lines = build
    end

    def short = lines.select(&:short?)

    # The lot a line takes at its place: the first to expire with enough, else the first to expire with any.
    def lot_for(line)
      lots = StockLevel.where(organization_id: @kit.organization_id, item_id: line.item.id, location_id: line.location.id)
                       .where.not(lot_id: nil).where("quantity > 0").includes(:lot).to_a
                       .sort_by { |s| [ s.lot.expires_on ? 0 : 1, s.lot.expires_on || Date.current, s.lot.number ] }
      (lots.find { |s| s.quantity >= line.quantity } || lots.first)&.lot
    end

    private

    def build
      kit_lines = @kit.lines.to_a
      levels = stock(kit_lines.map(&:item_id))
      last = last_taken(kit_lines.map(&:item_id))
      by_id = @locations.index_by(&:id)
      kit_lines.map do |kit_line|
        item = kit_line.item
        typed = @amounts[kit_line.id.to_s].presence
        quantity = typed ? Quantity.parse(typed.to_s) : kit_line.quantity
        options = levels.fetch(item.id, []).map do |location_id, rows|
          Option.new(location: by_id.fetch(location_id), quantity: rows.sum { |r| r[:quantity] },
                     usable: item.track_lots? ? rows.map { |r| r[:quantity] }.max : rows.sum { |r| r[:quantity] })
        end.sort_by { |o| -o.quantity }
        chosen = by_id[@places[kit_line.id.to_s].to_i] || @everywhere
        Line.new(kit_line:, item:, quantity:, options:, location: chosen || starting_place(options, quantity, last[item.id]))
      end
    end

    def starting_place(options, quantity, last_id)
      enough = options.select { |o| quantity.nil? || o.usable >= quantity }
      (enough.find { |o| o.location.id == last_id } || enough.first || options.first)&.location || @locations.first
    end

    # { item id => { location id => [{ lot_id:, quantity: }] } } at the places this person can use, with stock.
    def stock(item_ids)
      StockLevel.where(organization_id: @kit.organization_id, item_id: item_ids, location_id: @locations.map(&:id))
                .where("quantity > 0").pluck(:item_id, :location_id, :lot_id, :quantity)
                .group_by(&:first).transform_values { |rows| rows.group_by(&:second).transform_values { |r| r.map { |_, _, lot_id, q| { lot_id:, quantity: q } } } }
    end

    # { item id => the place this person last used it from }, among the places they can use.
    def last_taken(item_ids)
      return {} if item_ids.empty?
      StockMovement.joins(:stock_transaction)
                   .where(organization_id: @kit.organization_id, item_id: item_ids, reason: "usage", location_id: @locations.map(&:id))
                   .where(stock_transactions: { user_id: @membership.user_id })
                   .select("DISTINCT ON (stock_movements.item_id) stock_movements.item_id, stock_movements.location_id")
                   .order("stock_movements.item_id, stock_movements.id DESC")
                   .to_h { |m| [ m.item_id, m.location_id ] }
    end
  end
end
