module Counts
  # How recently stock was counted, per item: an item is as fresh as the least
  # recently counted place it's stocked (that the member can see), and "never"
  # if any of them has never been counted. Buckets don't overlap. Worked out
  # in SQL (constant fragments; the database supplies the time) so large
  # catalogs don't load every item.
  class Freshness
    BUCKETS = {
      "7" => "In the last 7 days",
      "30" => "8–30 days ago",
      "90" => "31–90 days ago",
      "stale" => "Over 90 days ago",
      "never" => "Never counted"
    }.freeze
    STALE_DAYS = 90

    NOW = "timezone('UTC', now())" # stock_levels.last_counted_at is UTC without a zone
    CONDITIONS = {
      "7" => "NOT freshness.never AND freshness.oldest >= #{NOW} - interval '7 days'",
      "30" => "NOT freshness.never AND freshness.oldest >= #{NOW} - interval '30 days' AND freshness.oldest < #{NOW} - interval '7 days'",
      "90" => "NOT freshness.never AND freshness.oldest >= #{NOW} - interval '90 days' AND freshness.oldest < #{NOW} - interval '30 days'",
      "stale" => "NOT freshness.never AND freshness.oldest < #{NOW} - interval '90 days'",
      "never" => "freshness.never"
    }.freeze
    COUNT_SQL = CONDITIONS.values.map { |condition| "COUNT(*) FILTER (WHERE #{condition})" }.freeze
    AVERAGE_DAYS_SQL = "AVG(EXTRACT(EPOCH FROM (#{NOW} - freshness.oldest)) / 86400)".freeze

    def initialize(organization, membership: nil)
      @organization, @membership = organization, membership
    end

    # { "7" => n, "30" => n, "90" => n, "stale" => n, "never" => n }
    def counts
      @counts ||= CONDITIONS.keys.zip(per_item_table.pick(*COUNT_SQL.map { |sql| Arel.sql(sql) }).map(&:to_i)).to_h
    end

    def total = counts.values.sum
    def not_counted_lately = counts["stale"] + counts["never"]

    # Average days since the least recently counted place, over items counted at least once.
    def average_days
      @average_days ||= per_item_table.where("NOT freshness.never").pick(Arel.sql(AVERAGE_DAYS_SQL))&.to_f&.round
    end

    # Item ids in a bucket, as a subquery for filtering item lists.
    def item_ids(bucket)
      condition = CONDITIONS.fetch(bucket.to_s) { raise ArgumentError, "Unknown bucket" }
      per_item_table.where(condition).select("freshness.item_id")
    end

    private

    def per_item_table = StockLevel.unscoped.from(per_item, :freshness)

    def per_item
      levels = StockLevel.where(organization_id: @organization.id).where.not(quantity: 0)
                         .joins(:item, :location).where("items.archived_at IS NULL AND locations.archived_at IS NULL")
      levels = levels.where(location_id: @membership.visible_locations.select(:id)) if @membership&.restricted_to_locations?
      levels.group(:item_id).select("stock_levels.item_id, bool_or(stock_levels.last_counted_at IS NULL) AS never, MIN(stock_levels.last_counted_at) AS oldest")
    end
  end
end
