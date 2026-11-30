module Reports
  class PurchaseOrdersReport < Base
    report title: "Purchase orders", description: "Orders by vendor and status, with totals and lines that arrived short.", filters: %i[date_from date_to vendor_id status], group: "Purchasing"

    def columns
      [ Column.new(key: :reference, label: "PO", type: :code), Column.new(key: :vendor, label: "Vendor"), Column.new(key: :status, label: "Status", type: :status),
        Column.new(key: :created, label: "Created", type: :date), Column.new(key: :expected, label: "Expected", type: :date),
        Column.new(key: :lines, label: "Lines", type: :integer), Column.new(key: :short, label: "Lines short", type: :integer),
        Column.new(key: :total, label: "Total", type: :money, cost: true) ]
    end

    def query
      scope = organization.purchase_orders.includes(:vendor, :lines).order(created_at: :desc)
      scope = scope.where(created_at: date_range) if date_range
      scope = scope.where(vendor_id: filters[:vendor_id]) if filters[:vendor_id]
      scope = scope.where(status: filters[:status]) if filters[:status]
      scope
    end

    def row(po)
      { reference: po.reference, vendor: po.vendor.name, status: po.status_label, created: po.created_at.to_date, expected: po.expected_on,
        lines: po.lines.size, short: po.lines.count { |l| l.quantity_short.positive? }, total: po.total, links: { reference: po } }
    end

    def self.status_options = PurchaseOrder::STATUSES.invert.to_a
  end
end
