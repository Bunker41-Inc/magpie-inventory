module Inventory
  # Rebuilds balances from the movement history and compares them with the
  # projections. Used by `bin/rails inventory:verify`, tests, and support.
  class Verifier
    Report = Data.define(:problems) do
      def ok? = problems.empty?
    end

    def initialize(organization)
      @organization = organization
    end

    def run
      Report.new(problems: level_mismatches + item_total_mismatches + serial_mismatches)
    end

    private

    def org_id = @organization.id

    def select_all(sql)
      ActiveRecord::Base.connection.select_all(ActiveRecord::Base.sanitize_sql([ sql, { org: org_id } ])).to_a
    end

    def level_mismatches
      select_all(<<~SQL).map { |r| { type: :stock_level, **r.symbolize_keys } }
        SELECT COALESCE(l.item_id, m.item_id) AS item_id, COALESCE(l.location_id, m.location_id) AS location_id,
               COALESCE(l.lot_id, m.lot_id) AS lot_id, COALESCE(l.quantity, 0) AS projected, COALESCE(m.total, 0) AS ledger
        FROM (SELECT * FROM stock_levels WHERE organization_id = :org) l
        FULL OUTER JOIN (
          SELECT item_id, location_id, lot_id, SUM(quantity_delta) AS total
          FROM stock_movements WHERE organization_id = :org GROUP BY item_id, location_id, lot_id
        ) m ON m.item_id = l.item_id AND m.location_id = l.location_id AND m.lot_id IS NOT DISTINCT FROM l.lot_id
        WHERE COALESCE(l.quantity, 0) <> COALESCE(m.total, 0)
      SQL
    end

    def item_total_mismatches
      select_all(<<~SQL).map { |r| { type: :item_total, **r.symbolize_keys } }
        SELECT i.id AS item_id, i.quantity_on_hand AS projected, COALESCE(SUM(l.quantity), 0) AS ledger
        FROM items i LEFT JOIN stock_levels l ON l.item_id = i.id AND l.organization_id = i.organization_id
        WHERE i.organization_id = :org
        GROUP BY i.id HAVING i.quantity_on_hand <> COALESCE(SUM(l.quantity), 0)
      SQL
    end

    def serial_mismatches
      select_all(<<~SQL).map { |r| { type: :serial_units, **r.symbolize_keys } }
        SELECT l.item_id, l.location_id, l.quantity AS projected, COUNT(u.id) AS ledger
        FROM stock_levels l
        JOIN items i ON i.id = l.item_id AND i.serialized
        LEFT JOIN item_units u ON u.item_id = l.item_id AND u.location_id = l.location_id AND u.status = 'in_stock'
        WHERE l.organization_id = :org
        GROUP BY l.item_id, l.location_id, l.quantity HAVING l.quantity <> COUNT(u.id)
      SQL
    end
  end
end
