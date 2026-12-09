module Purchasing
  # How long each vendor's orders really take (ADR-078): from the day an order was placed (marked ordered or emailed) to
  # the day its first delivery was received, in the organization's days. The middle of the last RECENT orders that
  # arrived, once there are at least MIN_ORDERS of them; fewer says nothing. What someone typed as the vendor's lead time
  # always wins, and is never changed here: the learned one stands in only where none is typed (Vendor#lead_time), and
  # the vendor's page offers it with one tap.
  class LeadTimes
    MIN_ORDERS = 3
    RECENT = 10

    # days: the usual lead time; orders: how many orders it's worked out from.
    Learned = Data.define(:vendor_id, :days, :orders)

    # The lead time a forecast or an expected date uses, and where it came from: :typed (on the vendor), :learned (from
    # its orders) or :assumed (Inventory::Forecast::DEFAULT_LEAD_DAYS, when neither is known or there's no vendor).
    Lead = Data.define(:days, :source, :vendor, :orders) do
      def typed? = source == :typed
      def learned? = source == :learned
      def assumed? = source == :assumed
    end

    def initialize(organization)
      @org = organization
    end

    # { vendor_id => Learned }, for every vendor with enough orders.
    def all
      @all ||= learn.index_by(&:vendor_id)
    end

    def for(vendor) = vendor && all[vendor.id]

    # The lead time to plan with for this vendor (nil: no vendor), typed first, then learned, else assumed.
    def lead_for(vendor)
      return Lead.new(days: Inventory::Forecast::DEFAULT_LEAD_DAYS, source: :assumed, vendor: nil, orders: 0) unless vendor
      if vendor.lead_time_days
        Lead.new(days: vendor.lead_time_days, source: :typed, vendor:, orders: self.for(vendor)&.orders.to_i)
      elsif (learned = self.for(vendor))
        Lead.new(days: learned.days, source: :learned, vendor:, orders: learned.orders)
      else
        Lead.new(days: Inventory::Forecast::DEFAULT_LEAD_DAYS, source: :assumed, vendor:, orders: 0)
      end
    end

    private

    def learn
      zone = @org.zone.tzinfo.name
      local = ->(column) { "((#{column} AT TIME ZONE 'UTC') AT TIME ZONE :zone)::date" }
      sql = <<~SQL.squish
        WITH firsts AS (
          SELECT po.id, po.vendor_id, po.ordered_at, MIN(r.received_at) AS received_at
          FROM purchase_orders po
          JOIN receipts r ON r.organization_id = po.organization_id AND r.purchase_order_id = po.id
          WHERE po.organization_id = :org AND po.ordered_at IS NOT NULL
          GROUP BY po.id, po.vendor_id, po.ordered_at
        ), ranked AS (
          SELECT vendor_id, #{local.('received_at')} - #{local.('ordered_at')} AS days,
                 ROW_NUMBER() OVER (PARTITION BY vendor_id ORDER BY ordered_at DESC, id DESC) AS n
          FROM firsts WHERE received_at >= ordered_at
        )
        SELECT vendor_id, ROUND(percentile_cont(0.5) WITHIN GROUP (ORDER BY days))::integer AS days, COUNT(*) AS orders
        FROM ranked WHERE n <= :recent GROUP BY vendor_id HAVING COUNT(*) >= :min_orders
      SQL
      rows = ActiveRecord::Base.connection.select_rows(ActiveRecord::Base.sanitize_sql_array([ sql, { org: @org.id, zone:, recent: RECENT, min_orders: MIN_ORDERS } ]))
      rows.map { |vendor_id, days, orders| Learned.new(vendor_id: vendor_id.to_i, days: days.to_i, orders: orders.to_i) }
    end
  end
end
