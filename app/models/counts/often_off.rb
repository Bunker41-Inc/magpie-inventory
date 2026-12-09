module Counts
  # Items, and places, whose counts are often off what was expected (ADR-079), from what completed counts found (each
  # counted line keeps whether its record was right, as accuracy counts it, and its difference: Counts::Results). An
  # item is often off when its record was wrong in at least 3 of its last 4 counts, or in 2 or more whose differences
  # add up to a lot of money at its cost. A place is often off when a third or more of the lines counted there in its
  # last 4 counts were wrong (3 at least). Counts completed in the last year only. Nothing here says what was expected,
  # so it can be shown to counters too.
  class OftenOff
    LAST_COUNTS = 4
    OFF_COUNTS = 3
    DRIFT_COUNTS = 2
    DRIFT_VALUE = 250 # in the organization's currency
    PLACE_SHARE = Rational(1, 3)
    PLACE_LINES = 3
    WITHIN = 1.year

    Flag = Data.define(:item, :counts, :off, :drift) do
      def label = "Often off: #{off} of the last #{counts} counts"
    end
    PlaceFlag = Data.define(:location, :lines, :off)

    def initialize(organization, item_ids: nil, now: Time.current)
      @org, @item_ids, @since = organization, item_ids, now - WITHIN
    end

    # Most often off first, then by the money it drifted.
    def items
      @items ||= begin
        rows = select_rows(item_sql)
        items = @org.items.where(id: rows.map { |row| row["item_id"] }).index_by(&:id)
        rows.filter_map do |row|
          item = items[row["item_id"]] or next
          off, counts = row["off"].to_i, row["counts"].to_i
          drift = item.cost && BigDecimal(row["drift"].to_s) * item.cost
          next unless off >= OFF_COUNTS || (off >= DRIFT_COUNTS && drift && drift >= DRIFT_VALUE)
          Flag.new(item:, counts:, off:, drift:)
        end.sort_by { |flag| [ -flag.off, -(flag.drift || 0), flag.item.name.downcase, flag.item.id ] }
      end
    end

    def for(item) = items.find { |flag| flag.item.id == item.id }
    def any? = items.any?
    def item_ids = items.map { |flag| flag.item.id }

    def places(membership: nil)
      rows = select_rows(place_sql)
      locations = @org.locations.active.where(id: rows.map { |row| row["location_id"] })
      locations = locations.where(id: membership.visible_locations.select(:id)) if membership&.restricted_to_locations?
      locations = locations.index_by(&:id)
      rows.filter_map do |row|
        location = locations[row["location_id"]] or next
        PlaceFlag.new(location:, lines: row["lines"].to_i, off: row["off"].to_i)
      end.sort_by { |flag| [ -Rational(flag.off, flag.lines), -flag.off, flag.location.path_name ] }
    end

    private

    def select_rows(sql) = ActiveRecord::Base.connection.select_all(sql).to_a

    # A counted line of a completed count was off when its record was wrong: a difference beyond the tolerance that
    # the reviewer didn't put down to the count (Counts::Results.matched?).
    OFF = "NOT l.matched"

    def lines_sql(group)
      filter = @item_ids ? StockCount.sanitize_sql([ "AND l.item_id IN (?)", @item_ids.presence || [ 0 ] ]) : ""
      StockCount.sanitize_sql([ <<~SQL, org: @org.id, since: @since ])
        SELECT #{group}, c.id AS count_id, c.completed_at, COUNT(*) AS lines, COUNT(*) FILTER (WHERE #{OFF}) AS off_lines,
               BOOL_OR(#{OFF}) AS off, COALESCE(SUM(ABS(l.variance)) FILTER (WHERE #{OFF}), 0) AS drift
        FROM stock_count_lines l JOIN stock_counts c ON c.id = l.stock_count_id
        WHERE l.organization_id = :org AND l.matched IS NOT NULL AND c.status = 'completed' AND c.completed_at > :since #{filter}
        GROUP BY #{group}, c.id, c.completed_at
      SQL
    end

    def item_sql
      <<~SQL
        SELECT item_id, COUNT(*) AS counts, COUNT(*) FILTER (WHERE off) AS off, SUM(drift) AS drift
        FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY item_id ORDER BY completed_at DESC, count_id DESC) AS n FROM (#{lines_sql('l.item_id')}) per_count) ranked
        WHERE n <= #{LAST_COUNTS}
        GROUP BY item_id
        HAVING COUNT(*) FILTER (WHERE off) >= #{DRIFT_COUNTS}
      SQL
    end

    def place_sql
      <<~SQL
        SELECT location_id, SUM(lines) AS lines, SUM(off_lines) AS off
        FROM (SELECT *, ROW_NUMBER() OVER (PARTITION BY location_id ORDER BY completed_at DESC, count_id DESC) AS n FROM (#{lines_sql('l.location_id')}) per_count) ranked
        WHERE n <= #{LAST_COUNTS}
        GROUP BY location_id
        HAVING SUM(off_lines) >= #{PLACE_LINES} AND SUM(off_lines) * #{PLACE_SHARE.denominator} >= SUM(lines) * #{PLACE_SHARE.numerator}
      SQL
    end
  end
end
