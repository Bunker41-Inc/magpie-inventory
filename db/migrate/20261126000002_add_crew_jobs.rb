class AddCrewJobs < ActiveRecord::Migration[8.1]
  # The buttons on a role's crew Home (ADR-034); empty means the business
  # type's own set (Organizations::Presets). The built-in Crew role also picks
  # and checks tools out, so every business type's buttons work for it.
  def up
    add_column :roles, :crew_jobs, :string, array: true, null: false, default: []
    execute <<~SQL
      UPDATE roles SET permissions = ARRAY(SELECT DISTINCT unnest(permissions || ARRAY['picking.perform', 'checkouts.manage']::varchar[]) ORDER BY 1)
      WHERE key = 'crew' AND system
    SQL
    execute <<~SQL
      UPDATE roles SET description = #{connection.quote(Permissions::SYSTEM_ROLES.dig("crew", :description))}
      WHERE key = 'crew' AND system AND description = 'Counts, logs waste, takes in deliveries and moves stock, on simple screens.'
    SQL
  end

  def down
    execute <<~SQL
      UPDATE roles SET permissions = ARRAY(SELECT p FROM unnest(permissions) p WHERE p NOT IN ('picking.perform', 'checkouts.manage') ORDER BY 1)
      WHERE key = 'crew' AND system
    SQL
    remove_column :roles, :crew_jobs
  end
end
