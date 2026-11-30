module Counts
  # Starts counting: snapshots the expected quantity of every stock level in
  # scope. Scope rows are locked FOR SHARE first, so in-flight stock changes
  # finish before the snapshot and later ones wait until it's taken; then
  # snapshot_at is read from the database clock. Every movement is therefore
  # unambiguously before (included in expected) or after (created_at >
  # snapshot_at) the snapshot.
  class Start
    def self.call(**) = new(**).call

    def initialize(count:, actor:)
      @count, @actor = count, actor
    end

    def call
      raise Authorization::NotAuthorized unless @actor.can?("counts.manage")
      StockCount.transaction do
        @count.lock!
        raise InvalidTransition, "This count has already started" unless @count.draft?
        where, binds = Scope.new(@count).conditions

        ActiveRecord::Base.connection.execute(StockCount.sanitize_sql([ <<~SQL, binds ]))
          SELECT l.id FROM stock_levels l
          JOIN items i ON i.id = l.item_id AND i.organization_id = l.organization_id
          JOIN locations loc ON loc.id = l.location_id AND loc.organization_id = l.organization_id
          WHERE #{where}
          ORDER BY l.item_id, l.location_id, l.lot_id NULLS FIRST
          FOR SHARE OF l
        SQL
        snapshot_at = Inventory::Clock.now

        ActiveRecord::Base.connection.execute(StockCount.sanitize_sql([ <<~SQL, binds.merge(count_id: @count.id, now: snapshot_at) ]))
          INSERT INTO stock_count_lines (organization_id, stock_count_id, item_id, location_id, lot_id, expected_quantity, status, created_at, updated_at)
          SELECT l.organization_id, :count_id, l.item_id, l.location_id, l.lot_id, l.quantity, 'pending', :now, :now
          FROM stock_levels l
          JOIN items i ON i.id = l.item_id AND i.organization_id = l.organization_id
          JOIN locations loc ON loc.id = l.location_id AND loc.organization_id = l.organization_id
          WHERE #{where} AND l.quantity <> 0
          ON CONFLICT DO NOTHING
        SQL

        add_zero_lines_for_selected_items(snapshot_at)
        @count.transition_to!(:in_progress, snapshot_at:, started_at: snapshot_at)
        @count.refresh_progress!
      end
      Alerts::Notifier.count_assigned(@count, actor: @actor)
      @count
    end

    private

    # Selected items with no stock in scope still get a line (expected 0) when
    # the count targets exactly one location, so they can be counted there.
    def add_zero_lines_for_selected_items(snapshot_at)
      return if @count.scope_item_ids.empty? || @count.scope_location_ids.size != 1
      location = @count.organization.locations.find(@count.scope_location_ids.first)
      existing = @count.lines.pluck(:item_id)
      @count.organization.items.active.where(id: @count.scope_item_ids - existing).where(track_lots: false).find_each do |item|
        @count.lines.create!(organization: @count.organization, item:, location:, expected_quantity: 0, created_at: snapshot_at)
      end
    end
  end
end
