# Support access with the owner's consent (ADR-029). An owner grants Magpie
# support time-limited access to the organization; each time a staff member
# uses it, a support session is recorded and the owners are emailed.
class CreateSupportAccess < ActiveRecord::Migration[8.1]
  def change
    create_table :support_grants do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :granted_by, null: false, foreign_key: { to_table: :users }
      t.string :access, null: false, default: "view"
      t.text :note
      t.datetime :expires_at, null: false
      t.datetime :revoked_at
      t.references :revoked_by, foreign_key: { to_table: :users }
      t.timestamps
      t.check_constraint "access IN ('view', 'full')", name: "support_grants_access_check"
    end
    add_index :support_grants, %i[organization_id id], unique: true
    add_index :support_grants, %i[organization_id expires_at], where: "revoked_at IS NULL", name: "index_support_grants_open"

    create_table :support_sessions do |t|
      t.references :organization, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.bigint :support_grant_id, null: false
      t.references :user, null: false, foreign_key: true
      t.text :reason, null: false
      t.datetime :started_at, null: false
      t.datetime :ended_at
      t.timestamps
    end
    add_index :support_sessions, %i[organization_id id], unique: true
    add_index :support_sessions, %i[organization_id support_grant_id]
    add_index :support_sessions, %i[user_id organization_id], where: "ended_at IS NULL", name: "index_support_sessions_open"
    add_foreign_key :support_sessions, :support_grants, column: %i[organization_id support_grant_id], primary_key: %i[organization_id id]
  end
end
