module Alerts
  # Needs attention, grouped (ADR-079): open alerts by kind, and low and out of stock by vendor ("Northern Filtration:
  # 193 low or out"), each group with what can be done to all of it at once. Only what this member may see
  # (Alert.visible_to). Counted in one grouped query, however many alerts there are.
  class Groups
    Group = Data.define(:key, :kind, :vendor, :count, :out, :oldest) do
      def stock? = kind == "stock"
      def severity = (stock? ? (out.positive? ? "critical" : "warning") : SEVERITY.fetch(kind, "warning"))

      def title
        n = ActiveSupport::NumberHelper.number_to_delimited(count)
        case kind
        when "stock" then "#{vendor&.name || 'No vendor'}: #{n} low or out"
        when "expired" then count == 1 ? "1 lot has expired" : "#{n} lots have expired"
        when "expiring" then count == 1 ? "1 lot expiring soon" : "#{n} lots expiring soon"
        when "maintenance_due" then "#{n} due for maintenance"
        when "checkout_overdue" then count == 1 ? "1 overdue check-out" : "#{n} overdue check-outs"
        when "count_overdue" then count == 1 ? "1 count past its due date" : "#{n} counts past their due date"
        when "count_review" then count == 1 ? "1 count ready for review" : "#{n} counts ready for review"
        else "#{n} #{Alert::KINDS.fetch(kind, kind.humanize).downcase}"
        end
      end
    end

    # Most serious first: expired lots, then stock (out of stock before low), then the rest.
    ORDER = %w[expired stock checkout_overdue expiring maintenance_due count_overdue count_review].freeze
    SEVERITY = { "expired" => "critical", "count_review" => "info" }.freeze
    GROUP_SQL = "CASE WHEN alerts.kind IN ('low_stock', 'out_of_stock') THEN 'stock' ELSE alerts.kind END".freeze
    ITEMS_JOIN = "LEFT JOIN items ON alerts.subject_type = 'Item' AND items.id = alerts.subject_id AND alerts.kind IN ('low_stock', 'out_of_stock')".freeze

    def initialize(organization, membership:)
      @org, @membership = organization, membership
    end

    def scope = Alert.open.where(organization: @org).visible_to(@membership)

    def all
      @all ||= begin
        rows = scope.joins(ITEMS_JOIN).group(Arel.sql(GROUP_SQL), "items.vendor_id")
                    .pluck(Arel.sql(GROUP_SQL), "items.vendor_id", Arel.sql("COUNT(*)"),
                           Arel.sql("COUNT(*) FILTER (WHERE alerts.kind = 'out_of_stock')"), Arel.sql("MIN(alerts.triggered_at)"))
        vendors = @org.vendors.where(id: rows.filter_map { |row| row[1] }).index_by(&:id)
        rows.map do |kind, vendor_id, count, out, oldest|
          Group.new(key: kind == "stock" ? "stock-#{vendor_id || 'none'}" : kind, kind:, vendor: vendors[vendor_id], count:, out:, oldest:)
        end.sort_by do |group|
          [ ORDER.index(group.kind) || ORDER.size, -group.out, -group.count, group.vendor ? 0 : 1, group.vendor&.name.to_s.downcase, group.kind ]
        end
      end
    end

    def total = all.sum(&:count)
    def kinds = scope.group(:kind).count
    def find(key) = all.find { |group| group.key == key.to_s }

    # The group's alerts, most serious first, then newest.
    def alerts(group)
      list = if group.stock?
        scope.where(kind: Alert::STOCK_KINDS).joins(ITEMS_JOIN).where(items: { vendor_id: group.vendor&.id })
      else
        scope.where(kind: group.kind)
      end
      list.order(Arel.sql("CASE alerts.severity WHEN 'critical' THEN 0 WHEN 'warning' THEN 1 ELSE 2 END"), triggered_at: :desc, id: :desc)
    end

    def item_ids(group) = alerts(group).reorder(nil).distinct.pluck(:subject_id)

    # Move before you buy (Inventory::Rebalance, as What to reorder plans it), by vendor: only for location minimums,
    # so only for the items one of them is alerting about.
    def moves_by_vendor
      @moves_by_vendor ||= begin
        ids = scope.where(kind: Alert::STOCK_KINDS).where("alerts.data ? 'location_id'").distinct.pluck(:subject_id)
        ids.empty? ? {} : Purchasing::ReorderSuggestions.new(@org, membership: @membership, item_ids: ids).moves.group_by { |move| move.item.vendor_id }
      end
    end

    def moves(group) = group.stock? ? moves_by_vendor.fetch(group.vendor&.id, []) : []

    # Dismissed by this person now, as one dismissal does (AlertsController#dismiss). Returns how many.
    def dismiss!(group, by:)
      now = Time.current
      Alert.where(id: alerts(group).reorder(nil).select(:id)).open.update_all(status: "dismissed", dismissed_by_id: by.id, dismissed_at: now, updated_at: now)
    end

    # Cleared since `since` (the start of today), and why.
    def cleared(since) = Alert.where(organization: @org).cleared_since(since).visible_to(@membership)
  end
end
