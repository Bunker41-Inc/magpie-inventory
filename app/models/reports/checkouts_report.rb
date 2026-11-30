module Reports
  class CheckoutsReport < Base
    report title: "Check-outs and returns", description: "Who borrowed what, due dates, returns and losses.", filters: %i[date_from date_to item_id status job_id], group: "Equipment"

    def columns
      [ Column.new(key: :item, label: "Item"), Column.new(key: :serial, label: "Serial", type: :code), Column.new(key: :holder, label: "With"),
        Column.new(key: :out, label: "Checked out", type: :datetime), Column.new(key: :due, label: "Due", type: :datetime),
        Column.new(key: :returned, label: "Returned", type: :datetime), Column.new(key: :quantity, label: "Quantity", type: :quantity),
        Column.new(key: :status, label: "Status", type: :status) ]
    end

    def query
      scope = organization.checkouts.where(location_id: visible_location_ids).includes(:item, :item_unit, :person, :job).order(checked_out_at: :desc)
      scope = scope.where(checked_out_at: date_range) if date_range
      scope = scope.where(item_id: filters[:item_id]) if filters[:item_id]
      scope = scope.where(job_id: filters[:job_id]) if filters[:job_id]
      scope = filters[:status] == "overdue" ? scope.overdue : scope.where(status: filters[:status]) if filters[:status]
      scope
    end

    def row(c)
      { item: c.item.name, serial: c.item_unit&.serial_number, holder: c.holder_name, out: c.checked_out_at, due: c.due_at,
        returned: c.returned_at, quantity: c.quantity, status: c.status_label, unit: c.item.unit_label, links: { item: c } }
    end

    def self.status_options = Checkout::STATUSES.invert.to_a + [ [ "Overdue", "overdue" ] ]
  end
end
