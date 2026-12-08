class RemoveCrewJobsFromRoles < ActiveRecord::Migration[8.1]
  # Crew Home buttons come from the business type (Organizations::Presets),
  # less what each person can't do; roles no longer pick their own (ADR-067).
  def change
    remove_column :roles, :crew_jobs, :string, array: true, null: false, default: []
  end
end
