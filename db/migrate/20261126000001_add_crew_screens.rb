class AddCrewScreens < ActiveRecord::Migration[8.1]
  WASTE_REASONS = %w[expired spoiled spilled made_wrong].freeze
  OLD_REASONS = %w[initial receipt usage transfer_out transfer_in checkout return damage loss correction count_adjustment pick reversal import found].freeze
  CREW_PERMISSIONS = %w[counts.perform purchasing.receive stock.adjust stock.move].freeze

  # Crew screens (ADR-033): a role setting that shows store staff only their
  # daily work, a built-in Crew role that has it, and waste reasons.
  def up
    add_column :roles, :crew_screens, :boolean, null: false, default: false

    # Every existing organization gets the built-in Crew role new ones are
    # created with. A custom role already called "Crew" keeps its name.
    execute <<~SQL
      INSERT INTO roles (organization_id, key, name, description, permissions, system, crew_screens, created_at, updated_at)
      SELECT o.id, 'crew',
             CASE WHEN EXISTS (SELECT 1 FROM roles r WHERE r.organization_id = o.id AND lower(r.name) = 'crew') THEN 'Store crew' ELSE 'Crew' END,
             #{connection.quote(Permissions::SYSTEM_ROLES.dig("crew", :description))},
             ARRAY[#{CREW_PERMISSIONS.map { |p| connection.quote(p) }.join(', ')}]::varchar[], true, true, now(), now()
      FROM organizations o
      WHERE NOT EXISTS (SELECT 1 FROM roles r WHERE r.organization_id = o.id AND r.key = 'crew')
    SQL

    replace_reason_check(OLD_REASONS + WASTE_REASONS)
  end

  def down
    replace_reason_check(OLD_REASONS)
    execute "DELETE FROM roles WHERE key = 'crew' AND system AND NOT EXISTS (SELECT 1 FROM memberships m WHERE m.role_id = roles.id)"
    remove_column :roles, :crew_screens
  end

  private

  def replace_reason_check(reasons)
    remove_check_constraint :stock_movements, name: "stock_movements_reason_check"
    add_check_constraint :stock_movements, "reason IN (#{reasons.map { |r| connection.quote(r) }.join(', ')})", name: "stock_movements_reason_check"
  end
end
