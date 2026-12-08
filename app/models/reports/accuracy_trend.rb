module Reports
  # Count accuracy over time, by site or by category: for each month (or
  # week), the share of counted lines whose records were right, from the line
  # results recorded when each count was completed (Counts::Results). Sites
  # are the ones on *Every site* (Locations::Overview): the top-level locations
  # the member can see, or the locations inside the one filtered to.
  # Count accuracy and differences' Trend view (ADR-069).
  # Categories are the top-level ones, each with the categories inside it.
  class AccuracyTrend < Base
    PERIODS = { "month" => 6, "week" => 12 }.freeze
    MAX_PERIODS = 24
    Group = Data.define(:id, :label)

    report title: "Accuracy trend", description: "How accurate your records were at each site or for each category, month by month.",
           filters: %i[date_from date_to kind status location_id category_id], group: "Counts"

    def self.kind_label = "Compare"
    def self.kind_blank = "Sites"
    def self.kind_options = [ [ "Categories", "category" ] ]
    def self.status_label = "Columns"
    def self.status_blank = "Months"
    def self.status_options = [ [ "Weeks", "week" ] ]

    def by_category? = filters[:kind] == "category"
    def weekly? = filters[:status] == "week"

    def columns
      [ Column.new(key: :group, label: by_category? ? "Category" : "Site"),
        *periods.map { |start| Column.new(key: period_key(start), label: period_label(start), type: :percent) },
        Column.new(key: :counted, label: "Lines counted", type: :integer), Column.new(key: :accuracy, label: "Overall", type: :percent),
        Column.new(key: :change, label: "Change") ]
    end

    def rows(limit: nil) = limit ? all_rows.first(limit) : all_rows
    def each_row(**, &) = all_rows.each(&)
    def count = all_rows.size

    def summary
      counted, matched = totals[:all].values.transpose.map(&:sum)
      return nil if counted.to_i.zero?
      { "Overall accuracy" => [ percent(matched, counted), :percent ], "Lines counted" => [ counted, :integer ] }
    end

    # Period starts, oldest first.
    def periods
      @periods ||= begin
        step = weekly? ? 1.week : 1.month
        first, last = bucket(range.begin.to_date), bucket(range.end.to_date)
        list = []
        list << (list.last ? list.last + step : first) while list.empty? || list.last + step <= last
        list.last(MAX_PERIODS)
      end
    end

    def period_note
      return if filters[:date_from] || filters[:date_to]
      span = weekly? ? "#{PERIODS['week']} weeks" : "#{PERIODS['month']} months"
      "No dates picked: showing the last #{span} (#{range.begin.strftime('%b %-d, %Y')} – #{range.end.strftime('%b %-d, %Y')})."
    end

    private

    def range
      @range ||= begin
        zone = organization.zone
        to = parse_date(filters[:date_to])&.then { |d| zone.local(d.year, d.month, d.day).end_of_day } || zone.now
        from = parse_date(filters[:date_from])&.then { |d| zone.local(d.year, d.month, d.day) } ||
               bucket(to.to_date - (weekly? ? (PERIODS["week"] - 1).weeks : (PERIODS["month"] - 1).months)).then { |d| zone.local(d.year, d.month, d.day) }
        from..to
      end
    end

    def bucket(date) = weekly? ? date.beginning_of_week : date.beginning_of_month
    def period_key(start) = :"p#{start.iso8601}"
    def period_label(start) = weekly? ? start.strftime("%b %-d") : start.strftime(start.year == Date.current.year ? "%b" : "%b %Y")
    def percent(matched, counted) = counted.to_i.zero? ? nil : (matched * 100.0 / counted).round(1)

    # { group id or :all => { period start => [counted, matched] } }
    def totals
      @totals ||= begin
        sums = Hash.new { |h, k| h[k] = Hash.new { |hh, kk| hh[kk] = [ 0, 0 ] } }
        line_results.each do |period, key, counted, matched|
          start = period.to_date
          group = by_category? ? key : site_of[key]
          [ group, :all ].each do |g|
            sums[g][start][0] += counted
            sums[g][start][1] += matched
          end
        end
        sums
      end
    end

    def line_results
      return [] if site_of.empty?
      zone = organization.zone.tzinfo.name
      period = Arel.sql(StockCount.sanitize_sql_array([ "date_trunc(?, timezone(?, timezone('UTC', stock_counts.completed_at)))", weekly? ? "week" : "month", zone ]))
      scope = StockCountLine.joins(:stock_count).where(organization_id: organization.id, location_id: site_of.keys)
                            .where(stock_counts: { status: "completed", completed_at: range.begin.utc..range.end.utc }).where.not(matched: nil)
      scope = scope.joins(:item).where(items: { category_id: category_subtree.select(:id) }) if filters[:category_id]
      key = by_category? ? "COALESCE(categories.ancestor_ids[1], categories.id)" : "stock_count_lines.location_id"
      scope = scope.joins(:item) if by_category? && !filters[:category_id]
      scope = scope.joins("LEFT JOIN categories ON categories.id = items.category_id") if by_category?
      scope.group(period, Arel.sql(key)).pluck(period, Arel.sql(key), Arel.sql("COUNT(*)"), Arel.sql("COUNT(*) FILTER (WHERE stock_count_lines.matched)"))
    end

    # Visible location id => the site it's in (the location filtered to
    # counts as a site of its own, for lines right at it).
    def site_of
      @site_of ||= begin
        within = membership.visible_locations.active.find_by(id: filters[:location_id]) if filters[:location_id]
        overview = Locations::Overview.new(organization, membership:, within:)
        @sites = overview.sites
        mapping = overview.site_of
        if overview.within
          @sites = [ overview.within, *@sites ]
          mapping = mapping.merge(overview.within.id => overview.within.id)
        end
        mapping
      end
    end

    def groups
      if by_category?
        ids = totals.keys - [ :all ]
        names = organization.categories.where(id: ids.compact).pluck(:id, :name).to_h
        ids.map { |id| Group.new(id:, label: id ? names[id] : "No category") }.sort_by { |g| [ g.id ? 0 : 1, g.label.to_s.downcase ] }
      else
        site_of
        @sites.select { |site| totals.key?(site.id) }.map { |site| Group.new(id: site.id, label: site.name) }
      end
    end

    def all_rows
      @all_rows ||= begin
        list = groups.map { |group| row_for(group.label, totals[group.id]) }
        list.size > 1 ? [ row_for("All", totals[:all]), *list ] : list
      end
    end

    def row_for(label, by_period)
      row = { group: label }
      periods.each { |start| row[period_key(start)] = by_period.key?(start) ? percent(by_period[start][1], by_period[start][0]) : nil }
      counted, matched = by_period.values.transpose.map(&:sum)
      row.merge!(counted: counted.to_i, accuracy: percent(matched.to_i, counted.to_i), change: change(by_period))
    end

    # From the first period with counts to the last, in percentage points.
    def change(by_period)
      seen = periods.select { |start| by_period.key?(start) }
      return nil if seen.size < 2
      first, last = [ seen.first, seen.last ].map { |start| by_period[start][1] * 100.0 / by_period[start][0] }
      points = (last - first).round(1)
      return "No change" if points.zero?
      format("%s%s pts", points.positive? ? "+" : "−", ActiveSupport::NumberHelper.number_to_rounded(points.abs, precision: 1, strip_insignificant_zeros: true))
    end
  end
end
