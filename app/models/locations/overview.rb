module Locations
  # Every site at once (ADR-027): each item's stock at each site side by side,
  # with each site's minimums. A "site" is a top-level location the member can
  # see, or a location inside the one being looked at; its figures include
  # everything inside it. With a single top-level location, its insides are
  # the sites.
  class Overview
    Cell = Data.define(:quantity, :minimum, :state) do
      def low? = %i[low out].include?(state)
    end

    STATE_RANK = { ok: 0, low: 1, out: 2 }.freeze
    OUT_SQL = "COUNT(*) FILTER (WHERE (#{ReorderLevel::ON_HAND_SQL}) <= 0)".freeze

    attr_reader :within, :sites

    def initialize(organization, membership:, within: nil)
      @org, @membership, @within = organization, membership, within
      @sites = columns
      return unless @within.nil? && @sites.one? && @sites.first.children.active.exists?
      @within, @auto = @sites.first, true
      @sites = columns
    end

    # The path to the location being looked at, as far up as the member can see.
    def trail
      return [] unless within
      within.path.select { |location| @membership.location_permitted?(location) }
    end

    # True when there's one top-level location and its insides are shown.
    def auto_drilled? = !!@auto

    # Visible, active location id => the site it's in.
    def site_of
      @site_of ||= begin
        ids = sites.map(&:id)
        ids.empty? ? {} : @membership.visible_locations.active.where("locations.id IN (:ids) OR locations.ancestor_ids && ARRAY[:ids]::bigint[]", ids:)
                                      .pluck(:id, :ancestor_ids).to_h { |id, ancestors| [ id, ids.include?(id) ? id : (ancestors & ids).first ] }
      end
    end

    # Site id => { items:, value:, minimums:, low:, out: }: items stocked, their
    # value, how many minimums are set inside the site and how many are low or out.
    def summaries
      @summaries ||= begin
        blank = sites.to_h { |site| [ site.id, { items: 0, value: 0, minimums: 0, low: 0, out: 0 } ] }
        if sites.any?
          stocked.joins(:location).group(site_sql).pluck(site_sql, Arel.sql("COUNT(DISTINCT stock_levels.item_id)"), Arel.sql("SUM(stock_levels.quantity * COALESCE(items.cost, 0))"))
                 .each { |site, items, value| blank[site].merge!(items:, value:) if blank[site] }
          minimums.current.group(site_sql).pluck(site_sql, Arel.sql("COUNT(*)")).each { |site, count| blank[site][:minimums] = count if blank[site] }
          minimums.current.below_minimum
                      .group(site_sql).pluck(site_sql, Arel.sql("COUNT(*)"), Arel.sql(OUT_SQL))
                      .each { |site, low, out| blank[site].merge!(low: low - out, out:) if blank[site] }
        end
        blank
      end
    end

    # Items stocked or with a minimum in these sites. filters: q, category_id (with the categories inside it),
    # state ("low").
    def items(filters = {})
      scope = @org.items.active
      scope = scope.where(id: stocked.select(:item_id)).or(scope.where(id: minimums.select(:item_id)))
      scope = scope.search(filters[:q]) if filters[:q].present?
      scope = scope.in_category_tree(filters[:category_id].to_i) if filters[:category_id].present?
      # Below a minimum here, or low against the item's own minimum (its total everywhere), as on Home.
      scope = scope.where(id: minimums.current.below_minimum.select(:item_id)).or(scope.where(id: @org.items.low_stock.select(:id))) if filters[:state] == "low"
      scope.includes(:unit).ordered
    end

    # [item id, site id] => Cell for the given items.
    def cells(items)
      ids = items.map(&:id)
      quantities = Hash.new(0)
      StockLevel.where(organization_id: @org.id, item_id: ids, location_id: site_of.keys).group(:item_id, :location_id).sum(:quantity)
                .each { |(item_id, location_id), quantity| quantities[[ item_id, site_of[location_id] ]] += quantity }
      exact, states = {}, Hash.new(:ok)
      minimums.where(item_id: ids).with_on_hand.each do |level|
        key = [ level.item_id, site_of[level.location_id] ]
        exact[key] = level.min_quantity if level.location_id == key.last
        states[key] = level.stock_state if STATE_RANK[level.stock_state] > STATE_RANK[states[key]]
      end
      (quantities.keys | exact.keys | states.keys).to_h { |key| [ key, Cell.new(quantity: quantities[key], minimum: exact[key], state: states[key]) ] }
    end

    def site_ids = sites.map(&:id)

    private

    def columns
      scope = @membership.visible_locations.active.ordered
      if within
        scope.where(parent_id: within.id).to_a
      elsif @membership.restricted_to_locations?
        allowed = @membership.allowed_location_ids
        scope.where(id: allowed).reject { |location| location.ancestor_ids.intersect?(allowed) }
      else
        scope.roots.to_a
      end
    end

    def stocked
      StockLevel.where(organization_id: @org.id, location_id: site_of.keys).where.not(quantity: 0).joins(:item).where("items.archived_at IS NULL")
    end

    def minimums = ReorderLevel.where(organization_id: @org.id, location_id: site_of.keys)

    # The site a location (joined as `locations`) is in.
    def site_sql
      @site_sql ||= Arel.sql(ReorderLevel.sanitize_sql_array([ "(SELECT s FROM unnest(ARRAY[?]::bigint[]) AS s WHERE s = locations.id OR s = ANY(locations.ancestor_ids) LIMIT 1)", site_ids ]))
    end
  end
end
